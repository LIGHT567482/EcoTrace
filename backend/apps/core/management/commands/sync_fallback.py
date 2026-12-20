import os
import tempfile

from django.conf import settings
from django.core.management import call_command
from django.core.management.base import BaseCommand
from django.db import connections

from apps.core.models import OfflineRequest


class Command(BaseCommand):
    help = (
        "Prepare the SQLite fallback database and mirror the primary database "
        "into it. Safe to run on every start."
    )

    def add_arguments(self, parser):
        parser.add_argument(
            "--refresh",
            action="store_true",
            help="Copy the current primary data into the SQLite fallback.",
        )
        parser.add_argument(
            "--force",
            action="store_true",
            help="Refresh even when queued offline writes exist.",
        )

    def handle(self, *args, **options):
        if not getattr(settings, "FALLBACK_ENABLED", False):
            self.stdout.write("SQLite fallback is disabled for this configuration.")
            return

        call_command(
            "migrate", database="fallback", interactive=False, verbosity=0
        )

        if not options["refresh"]:
            self.stdout.write("SQLite fallback schema is ready.")
            return

        try:
            with connections["default"].cursor() as cursor:
                cursor.execute("SELECT 1")
                cursor.fetchone()
        except Exception:
            self.stdout.write(
                "Primary database is unreachable; keeping the existing fallback."
            )
            return

        pending = OfflineRequest.objects.using("fallback").count()
        if pending and not options["force"]:
            self.stdout.write(
                f"{pending} offline request(s) are waiting to sync; not overwriting "
                "the fallback."
            )
            return

        with tempfile.NamedTemporaryFile(
            mode="w", suffix=".json", delete=False, encoding="utf-8"
        ) as handle:
            dump_path = handle.name
        try:
            with open(dump_path, "w", encoding="utf-8") as dump_file:
                call_command(
                    "dumpdata",
                    exclude=["contenttypes", "auth.permission", "sessions"],
                    stdout=dump_file,
                    verbosity=0,
                )
            call_command(
                "flush",
                database="fallback",
                interactive=False,
                verbosity=0,
            )
            call_command(
                "loaddata",
                dump_path,
                database="fallback",
                verbosity=0,
            )
        finally:
            try:
                os.remove(dump_path)
            except OSError:
                pass
        self.stdout.write(self.style.SUCCESS("SQLite fallback mirror refreshed."))
