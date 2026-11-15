import math

KANSANGA_CENTER_LATITUDE = 0.2872
KANSANGA_CENTER_LONGITUDE = 32.6078
KANSANGA_RADIUS_KM = 2.5


def is_within_kansanga(latitude, longitude):
    to_radians = math.radians
    lat1 = to_radians(KANSANGA_CENTER_LATITUDE)
    lat2 = to_radians(latitude)
    delta_lat = lat2 - lat1
    delta_lon = to_radians(longitude - KANSANGA_CENTER_LONGITUDE)
    haversine = (
        math.sin(delta_lat / 2) ** 2
        + math.cos(lat1) * math.cos(lat2) * math.sin(delta_lon / 2) ** 2
    )
    distance_km = 6371 * 2 * math.asin(math.sqrt(haversine))
    return distance_km <= KANSANGA_RADIUS_KM
