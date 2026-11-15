import math

from django.db import migrations

KANSANGA_LATITUDE = 0.2872
KANSANGA_LONGITUDE = 32.6078
KANSANGA_RADIUS_KM = 2.5


def _is_within_kansanga(latitude, longitude):
    lat1 = math.radians(KANSANGA_LATITUDE)
    lat2 = math.radians(latitude)
    delta_lat = lat2 - lat1
    delta_lon = math.radians(longitude - KANSANGA_LONGITUDE)
    haversine = (
        math.sin(delta_lat / 2) ** 2
        + math.cos(lat1) * math.cos(lat2) * math.sin(delta_lon / 2) ** 2
    )
    return 6371 * 2 * math.asin(math.sqrt(haversine)) <= KANSANGA_RADIUS_KM


def reanchor_saved_stations(apps, schema_editor):
    DropOffPoint = apps.get_model("waste", "DropOffPoint")
    for point in DropOffPoint.objects.exclude(latitude=None).exclude(longitude=None):
        if point.town.strip().casefold() != "kansanga":
            continue
        if _is_within_kansanga(point.latitude, point.longitude):
            continue
        point.latitude = None
        point.longitude = None
        point.is_active = False
        point.save(update_fields=["latitude", "longitude", "is_active"])


class Migration(migrations.Migration):
    dependencies = [
        ("waste", "0007_collected_weight_category_grouping"),
    ]

    operations = [
        migrations.RunPython(
            reanchor_saved_stations,
            migrations.RunPython.noop,
        ),
    ]
