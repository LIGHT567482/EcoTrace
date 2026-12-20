from django.conf import settings
from django.conf.urls.static import static
from django.contrib import admin
from django.db import connection
from django.http import JsonResponse
from django.urls import include, path


def health(_request):
    """Liveness probe that also proves the database is reachable.

    A 200 means the API and the database are both answering. When Postgres is
    down but the SQLite fallback is usable, report the fallback so the service
    stays up and keeps accepting writes.
    """
    try:
        with connection.cursor() as cursor:
            cursor.execute("SELECT 1")
            cursor.fetchone()
    except Exception:
        if getattr(settings, "FALLBACK_ENABLED", False):
            try:
                from apps.core.middleware import ensure_fallback_ready

                if ensure_fallback_ready():
                    return JsonResponse(
                        {"status": "ok", "database": "fallback"}
                    )
            except Exception:
                pass
        return JsonResponse(
            {"status": "error", "database": "unreachable"}, status=503
        )
    return JsonResponse({"status": "ok", "database": "up"})


urlpatterns = [
    path("", health),
    path("health/", health),
    path("api/health/", health),
    path("admin/", admin.site.urls),
    path("api/auth/", include("apps.core.auth_urls")),
    path("api/", include("apps.core.urls")),
    path("api/", include("apps.waste.urls")),
    path("api/", include("apps.rewards.urls")),
]

if settings.DEBUG:
    urlpatterns += static(settings.MEDIA_URL, document_root=settings.MEDIA_ROOT)
