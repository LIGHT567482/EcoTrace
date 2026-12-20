import base64
import time

from django.conf import settings
from django.contrib.auth import get_user_model
from django.core.management import call_command
from django.db import DatabaseError, connections
from django.http import JsonResponse

from .db_router import is_replaying, set_replaying, set_using_fallback
from .models import AuditLog, OfflineRequest

_probe_state = {"at": 0.0, "ok": True}
_fallback_ready = {"checked": False, "ok": False}
_last_replay = {"at": 0.0}
_replaying_now = {"active": False}


def mark_primary_down():
    _probe_state["at"] = time.monotonic()
    _probe_state["ok"] = False


def primary_available(force=False):
    if not getattr(settings, "FALLBACK_ENABLED", False):
        return True
    now = time.monotonic()
    if not force and now - _probe_state["at"] < 2:
        return _probe_state["ok"]
    try:
        with connections["default"].cursor() as cursor:
            cursor.execute("SELECT 1")
            cursor.fetchone()
        ok = True
    except Exception:
        try:
            connections["default"].close()
        except Exception:
            pass
        ok = False
    _probe_state["at"] = now
    _probe_state["ok"] = ok
    return ok


def ensure_fallback_ready():
    if _fallback_ready["checked"]:
        return _fallback_ready["ok"]
    try:
        connection = connections["fallback"]
        tables = set(connection.introspection.table_names())
        if "core_offlinerequest" not in tables or "core_user" not in tables:
            call_command(
                "migrate",
                database="fallback",
                interactive=False,
                verbosity=0,
            )
        _fallback_ready["ok"] = True
    except Exception:
        _fallback_ready["ok"] = False
    _fallback_ready["checked"] = True
    return _fallback_ready["ok"]


def _refresh_mirror():
    try:
        call_command("sync_fallback", "--refresh", verbosity=0)
    except Exception:
        pass


def replay_offline_requests(host):
    """Send queued SQLite writes to the primary database, in order."""
    if _replaying_now["active"] or not getattr(settings, "FALLBACK_ENABLED", False):
        return 0
    now = time.monotonic()
    if now - _last_replay["at"] < 5:
        return 0
    _last_replay["at"] = now
    if not ensure_fallback_ready():
        return 0
    import fcntl

    lock_file = None
    try:
        lock_path = str(connections["fallback"].settings_dict["NAME"]) + ".lock"
        lock_file = open(lock_path, "a+")
        try:
            fcntl.flock(lock_file, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except OSError:
            return 0
    except Exception:
        if lock_file is not None:
            lock_file.close()
        lock_file = None

    _replaying_now["active"] = True
    set_replaying(True)
    replayed = 0
    try:
        from rest_framework.test import APIClient

        pending = list(
            OfflineRequest.objects.using("fallback").order_by("id")[:200]
        )
        if not pending:
            return 0
        client = APIClient()
        for row in pending:
            if not primary_available():
                break
            user = None
            if row.user_id:
                user = (
                    get_user_model()
                    .objects.using("default")
                    .filter(pk=row.user_id)
                    .first()
                )
            client.force_authenticate(user=user)
            path = row.path
            if row.query_string:
                path = f"{path}?{row.query_string}"
            body = base64.b64decode(row.body) if row.body else b""
            try:
                response = client.generic(
                    row.method,
                    path,
                    data=body,
                    content_type=row.content_type or "application/json",
                    HTTP_HOST=host or "localhost",
                )
            except Exception as exc:
                OfflineRequest.objects.using("fallback").filter(pk=row.pk).update(
                    attempts=row.attempts + 1, last_error=str(exc)[:500]
                )
                mark_primary_down()
                break
            if response.status_code < 400:
                OfflineRequest.objects.using("fallback").filter(pk=row.pk).delete()
                replayed += 1
            elif response.status_code >= 500:
                mark_primary_down()
                break
            else:
                detail = getattr(response, "content", b"")[:500]
                OfflineRequest.objects.using("fallback").filter(pk=row.pk).update(
                    attempts=row.attempts + 1,
                    last_error=detail.decode("utf-8", "replace"),
                )
                if row.attempts + 1 >= 3:
                    OfflineRequest.objects.using("fallback").filter(pk=row.pk).delete()
        if replayed:
            remaining = OfflineRequest.objects.using("fallback").count()
            if remaining == 0:
                _refresh_mirror()
        return replayed
    except Exception:
        return replayed
    finally:
        set_replaying(False)
        _replaying_now["active"] = False
        if lock_file is not None:
            try:
                lock_file.close()
            except Exception:
                pass


class DatabaseFallbackMiddleware:
    """Use the SQLite mirror while Postgres is unavailable, then replay."""

    skipped_journal_paths = (
        "/api/auth/token/",
        "/api/auth/token/refresh/",
        "/api/health/",
        "/health/",
    )

    def __init__(self, get_response):
        self.get_response = get_response

    def __call__(self, request):
        if (
            not getattr(settings, "FALLBACK_ENABLED", False)
            or is_replaying()
        ):
            return self.get_response(request)

        try:
            raw_body = request.body
        except Exception:
            raw_body = b""

        if primary_available():
            try:
                replay_offline_requests(request.get_host())
            except Exception:
                pass
            try:
                return self.get_response(request)
            except DatabaseError:
                if not primary_available(force=True):
                    try:
                        connections["default"].close()
                    except Exception:
                        pass
                    mark_primary_down()
                    if ensure_fallback_ready():
                        return self._handle_fallback(request, raw_body)
                raise

        if not ensure_fallback_ready():
            return JsonResponse(
                {
                    "detail": (
                        "The database is unavailable and the offline fallback "
                        "could not be opened."
                    )
                },
                status=503,
            )
        return self._handle_fallback(request, raw_body)

    def _handle_fallback(self, request, raw_body):
        set_using_fallback(True)
        try:
            try:
                response = self.get_response(request)
            except DatabaseError:
                return JsonResponse(
                    {"detail": "The offline database could not complete the request."},
                    status=503,
                )
            self._journal(request, response, raw_body)
            return response
        finally:
            set_using_fallback(False)

    def _journal(self, request, response, raw_body):
        if request.method not in ("POST", "PUT", "PATCH", "DELETE"):
            return
        if response.status_code >= 400:
            return
        path = request.path_info
        if path.startswith(self.skipped_journal_paths):
            return
        user = getattr(request, "user", None)
        user_id = user.pk if user is not None and user.is_authenticated else None
        try:
            OfflineRequest.objects.using("fallback").create(
                method=request.method,
                path=path,
                query_string=request.META.get("QUERY_STRING", "")[:512],
                body=base64.b64encode(raw_body).decode("ascii"),
                content_type=request.META.get("CONTENT_TYPE", "")[:100],
                user_id=user_id,
            )
        except Exception:
            pass


class AuditLogMiddleware:
    audited_methods = {"GET", "POST", "PUT", "PATCH", "DELETE"}
    skipped_paths = ("/api/audit-logs/", "/api/health/", "/health/")

    def __init__(self, get_response):
        self.get_response = get_response

    def __call__(self, request):
        response = self.get_response(request)
        path = request.path_info
        is_api = path.startswith("/api/")
        is_django_admin = path.startswith("/admin/")
        if not is_api and not is_django_admin:
            return response
        if path.startswith(self.skipped_paths):
            return response
        if (
            request.method == "GET"
            and path == "/api/auth/notifications/"
            and request.GET.get("background") == "1"
        ):
            return response
        if request.method not in self.audited_methods:
            return response

        actor = self._get_actor(request, response)
        try:
            AuditLog.objects.create(
                actor=actor,
                action=f"{request.method} {path}",
                method=request.method,
                path=path,
                status_code=response.status_code,
            )
        except DatabaseError:
            # Never let audit logging (or a database outage) break the
            # response the client is actually waiting for.
            pass
        return response

    @staticmethod
    def _get_actor(request, response):
        user = getattr(request, "user", None)
        if user is not None and user.is_authenticated:
            return user

        response_data = getattr(response, "data", None)
        user_data = response_data.get("user") if isinstance(response_data, dict) else None
        user_id = user_data.get("id") if isinstance(user_data, dict) else None
        if user_id is None:
            return None

        return get_user_model().objects.filter(pk=user_id).first()
