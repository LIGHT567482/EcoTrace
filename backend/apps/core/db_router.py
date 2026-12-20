import threading

from django.conf import settings

_state = threading.local()


def set_using_fallback(enabled):
    _state.using_fallback = bool(enabled)


def is_using_fallback():
    return bool(getattr(_state, "using_fallback", False))


def set_replaying(enabled):
    _state.replaying = bool(enabled)


def is_replaying():
    return bool(getattr(_state, "replaying", False))


class FallbackRouter:
    """Send all ORM traffic to the SQLite mirror while the primary is down."""

    def db_for_read(self, model, **hints):
        if getattr(settings, "FALLBACK_ENABLED", False) and is_using_fallback():
            return "fallback"
        return "default"

    def db_for_write(self, model, **hints):
        if getattr(settings, "FALLBACK_ENABLED", False) and is_using_fallback():
            return "fallback"
        return "default"

    def allow_relation(self, obj1, obj2, **hints):
        return True

    def allow_migrate(self, db, app_label, model_name=None, **hints):
        if db == "fallback":
            return True
        return db == "default"
