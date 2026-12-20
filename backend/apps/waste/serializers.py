from decimal import Decimal

from django.utils.text import slugify
from rest_framework import serializers

from apps.core.serializers import UserSerializer
from apps.rewards.models import get_reward_policy

from .models import (
    Category,
    Certificate,
    CollectionRequest,
    DropOffPoint,
    Item,
    ItemType,
    ProcessingRecord,
    RequestEvent,
)
from .geo import is_within_kansanga


class ItemTypeSerializer(serializers.ModelSerializer):
    category_name = serializers.CharField(source="category.name", read_only=True)
    points_per_item = serializers.IntegerField(min_value=0, required=True)

    class Meta:
        model = ItemType
        fields = [
            "id",
            "category",
            "category_name",
            "name",
            "points_per_item",
            "hazardous",
            "is_active",
        ]


class CategorySerializer(serializers.ModelSerializer):
    types = ItemTypeSerializer(many=True, read_only=True)
    slug = serializers.SlugField(required=False, allow_blank=True)
    group_by = serializers.ChoiceField(choices=Category.GroupBy.choices, required=True)
    group_by_other = serializers.CharField(
        max_length=50, required=False, allow_blank=True
    )

    class Meta:
        model = Category
        fields = [
            "id",
            "name",
            "slug",
            "group_by",
            "group_by_other",
            "icon",
            "is_active",
            "types",
        ]

    def validate(self, attrs):
        group_by = attrs.get("group_by", getattr(self.instance, "group_by", None))
        group_by_other = attrs.get(
            "group_by_other", getattr(self.instance, "group_by_other", "")
        )
        if group_by == Category.GroupBy.OTHER and not group_by_other.strip():
            raise serializers.ValidationError(
                {"group_by_other": "Describe the category grouping."}
            )
        if group_by != Category.GroupBy.OTHER:
            attrs["group_by_other"] = ""
        return attrs

    def create(self, validated_data):
        slug = validated_data.pop("slug", "") or slugify(validated_data["name"])
        base_slug = slug or "category"
        slug = base_slug
        suffix = 2
        while Category.objects.filter(slug=slug).exists():
            slug = f"{base_slug}-{suffix}"
            suffix += 1
        return Category.objects.create(slug=slug, **validated_data)


class DropOffPointSerializer(serializers.ModelSerializer):
    latitude = serializers.FloatField(min_value=-90, max_value=90)
    longitude = serializers.FloatField(min_value=-180, max_value=180)

    class Meta:
        model = DropOffPoint
        fields = [
            "id",
            "name",
            "address",
            "town",
            "latitude",
            "longitude",
            "phone",
            "opening_hours",
            "is_active",
        ]

    def validate(self, attrs):
        town = attrs.get("town", getattr(self.instance, "town", "Kansanga"))
        latitude = attrs.get("latitude", getattr(self.instance, "latitude", None))
        longitude = attrs.get("longitude", getattr(self.instance, "longitude", None))

        if town.strip().casefold() != "kansanga":
            raise serializers.ValidationError(
                {"town": "Drop-off points can only be added in Kansanga."}
            )
        if latitude is None or longitude is None:
            raise serializers.ValidationError(
                "A map location inside Kansanga is required."
            )
        if not is_within_kansanga(latitude, longitude):
            raise serializers.ValidationError(
                {
                    "latitude": (
                        "Choose a location within the 2.5 km Kansanga station "
                        "area."
                    )
                }
            )
        attrs["town"] = "Kansanga"
        return attrs


class ItemSerializer(serializers.ModelSerializer):
    type_name = serializers.CharField(source="item_type.name", read_only=True)
    category_name = serializers.CharField(
        source="item_type.category.name", read_only=True
    )
    points = serializers.IntegerField(read_only=True)
    hazardous = serializers.BooleanField(read_only=True)
    item_type = serializers.PrimaryKeyRelatedField(
        queryset=ItemType.objects.filter(is_active=True, category__is_active=True),
        required=True,
    )
    quantity = serializers.IntegerField(min_value=1, required=True)
    condition = serializers.ChoiceField(choices=Item.Condition.choices, required=True)
    consumer_name = serializers.CharField(
        source="consumer.full_name", read_only=True, default=None
    )

    class Meta:
        model = Item
        fields = [
            "id",
            "item_type",
            "type_name",
            "category_name",
            "quantity",
            "condition",
            "notes",
            "photo",
            "points",
            "hazardous",
            "consumer_name",
            "created_at",
        ]
        read_only_fields = ["created_at"]


class RequestEventSerializer(serializers.ModelSerializer):
    # actor_id lets clients check "did I do this?" without guessing on names,
    # which are often blank for accounts registered with only a phone number.
    actor_id = serializers.SerializerMethodField()
    actor_name = serializers.SerializerMethodField()

    class Meta:
        model = RequestEvent
        fields = ["id", "status", "note", "actor_id", "actor_name", "created_at"]

    def get_actor_id(self, obj):
        return obj.actor_id

    def get_actor_name(self, obj):
        if obj.actor_id is None:
            return None
        return obj.actor.full_name or obj.actor.phone


class CertificateSerializer(serializers.ModelSerializer):
    measured_weight_kg = serializers.FloatField(
        source="request.measured_weight_kg",
        read_only=True,
    )

    class Meta:
        model = Certificate
        fields = ["id", "code", "summary", "measured_weight_kg", "issued_at"]


class ProcessingRecordSerializer(serializers.ModelSerializer):
    recycler_name = serializers.CharField(
        source="recycler.full_name", read_only=True, default=None
    )

    class Meta:
        model = ProcessingRecord
        fields = [
            "id",
            "items_expected",
            "items_received",
            "method",
            "notes",
            "recycler_name",
            "processed_at",
        ]


class CollectionRequestSerializer(serializers.ModelSerializer):
    items = ItemSerializer(many=True, read_only=True)
    item_ids = serializers.PrimaryKeyRelatedField(
        queryset=Item.objects.all(), many=True, write_only=True, required=False
    )
    events = RequestEventSerializer(many=True, read_only=True)
    certificate = CertificateSerializer(read_only=True)
    processing = ProcessingRecordSerializer(read_only=True)
    consumer_detail = UserSerializer(source="consumer", read_only=True)
    collector_name = serializers.SerializerMethodField()
    assigned_collector = serializers.SerializerMethodField()
    dropoff_point_detail = DropOffPointSerializer(
        source="dropoff_point", read_only=True, default=None
    )
    status_label = serializers.CharField(read_only=True)
    item_count = serializers.SerializerMethodField()
    reward_ugx = serializers.SerializerMethodField()
    hazardous_count = serializers.SerializerMethodField()
    pickup_confirmed = serializers.SerializerMethodField()
    pickup_confirmation_sent = serializers.SerializerMethodField()
    measured_weight_kg = serializers.FloatField(read_only=True)

    class Meta:
        model = CollectionRequest
        fields = [
            "id",
            "reference",
            "request_type",
            "status",
            "status_label",
            "items",
            "item_ids",
            "item_count",
            "reward_ugx",
            "measured_weight_kg",
            "hazardous_count",
            "dropoff_point",
            "dropoff_point_detail",
            "pickup_address",
            "latitude",
            "longitude",
            "preferred_date",
            "consumer_note",
            "reward_credited",
            "points_earned",
            "pickup_confirmed",
            "pickup_confirmation_sent",
            "pickup_confirmed_at",
            "consumer_detail",
            "collector_name",
            "assigned_collector",
            "events",
            "certificate",
            "processing",
            "created_at",
            "updated_at",
        ]
        read_only_fields = [
            "reference",
            "status",
            "measured_weight_kg",
            "reward_credited",
            "points_earned",
            "pickup_confirmed_at",
            "created_at",
            "updated_at",
        ]

    def get_item_count(self, obj):
        return sum(item.quantity for item in obj.items.all())

    def get_assigned_collector(self, obj):
        return obj.assigned_collector_id

    def get_reward_ugx(self, obj):
        policy = get_reward_policy()
        points = obj.points_earned
        if not obj.reward_credited:
            points = sum((item.points for item in obj.items.all()), 0)
            percent = (
                policy.pickup_points_percent
                if obj.request_type == CollectionRequest.Type.PICKUP
                else policy.dropoff_points_percent
            )
            points = int(
                (Decimal(points) * Decimal(percent) / Decimal(100)).quantize(
                    Decimal("1")
                )
            )
        amount = Decimal(points) * policy.ugx_per_point
        return str(amount.quantize(Decimal("0.01")))

    def get_collector_name(self, obj):
        if obj.assigned_collector_id is None:
            return None
        return obj.assigned_collector.full_name or obj.assigned_collector.phone

    def get_hazardous_count(self, obj):
        return sum(
            item.quantity for item in obj.items.all() if item.hazardous
        )

    def get_pickup_confirmed(self, obj):
        return obj.pickup_confirmed_at is not None

    def get_pickup_confirmation_sent(self, obj):
        return bool(obj.pickup_verification_hash)
