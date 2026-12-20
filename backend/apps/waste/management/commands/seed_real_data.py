from datetime import timedelta
from decimal import Decimal, ROUND_HALF_UP

from django.core.management import call_command
from django.core.management.base import BaseCommand
from django.db import transaction
from django.utils import timezone

from apps.core.models import Notification, StakeholderMessage, User
from apps.rewards.models import (
    PointTransaction,
    Redemption,
    get_or_create_wallet,
    get_reward_policy,
)
from apps.waste.models import (
    Category,
    Certificate,
    CollectionRequest,
    DropOffPoint,
    Item,
    ItemType,
    ProcessingRecord,
    RequestEvent,
)

PASSWORD = "12345"
DEMO_PHONE_PREFIX = "+256700900"
DEMO_CATEGORY_SLUG = "ecotrace-demo-electronics"

# (full_name, phone, role, town, address)
PEOPLE = [
    ("Grace Nakato", "+256772145890", User.Role.CONSUMER, "Kansanga", "Plot 14, Kansanga Main Road"),
    ("Daniel Okello", "+256701336421", User.Role.CONSUMER, "Kansanga", "Plot 9, Kansanga Lane"),
    ("Sarah Nansubuga", "+256782904617", User.Role.CONSUMER, "Ntinda", "Plot 22, Ntinda Road"),
    ("Moses Kato", "+256703558213", User.Role.CONSUMER, "Kansanga", "Plot 5, Kansanga Close"),
    ("Patricia Achieng", "+256775620984", User.Role.CONSUMER, "Makindye", "Plot 31, Makindye Road"),
    ("Brian Ssemwogerere", "+256759447102", User.Role.CONSUMER, "Kansanga", "Plot 18, Ggaba Road"),
    ("Josephine Namuli", "+256711823570", User.Role.CONSUMER, "Bugolobi", "Plot 7, Bugolobi Lane"),
    ("Peter Okumu", "+256726731845", User.Role.CONSUMER, "Wandegeya", "Plot 12, Wandegeya Road"),
    ("James Mugisha", "+256772318650", User.Role.COLLECTOR, "Kansanga", "Plot 3, Kansanga Main Road"),
    ("Esther Akello", "+256701984236", User.Role.COLLECTOR, "Kansanga", "Plot 11, Kansanga Lane"),
    ("Ronald Ssebunya", "+256782450917", User.Role.COLLECTOR, "Ntinda", "Plot 8, Ntinda Road"),
    ("Samuel Opio", "+256784201763", User.Role.COLLECTOR, "Makindye", "Plot 15, Makindye Road"),
    ("Rebecca Atim", "+256705918342", User.Role.COLLECTOR, "Wandegeya", "Plot 4, Wandegeya Lane"),
    ("Catherine Namukasa", "+256773612408", User.Role.RECYCLER, "Kansanga", "Plot 20, Ggaba Road"),
    ("Joseph Kigongo", "+256702845173", User.Role.RECYCLER, "Kansanga", "Plot 2, Kansanga Close"),
    ("Alex Tumusiime", "+256771590324", User.Role.ADMIN, "Kansanga", "Plot 6, Kansanga Main Road"),
]

DROP_OFFS = [
    ("Kansanga Market Collection Point", "Kansanga Market, opposite the taxi stage", 0.2925, 32.6130, "+256772910451", "Mon-Sat 8:00-18:00"),
    ("Ggaba Road E-Waste Bay", "Plot 24, Ggaba Road, Kansanga", 0.2835, 32.6180, "+256701845220", "Mon-Fri 8:00-17:00"),
    ("Kansanga Trading Centre Depot", "Plot 10, Kansanga Main Road", 0.2850, 32.6020, "+256782730194", "Mon-Sat 9:00-18:00"),
    ("Nsambya-Kansanga Recovery Point", "Nsambya Estates, Kansanga", 0.2960, 32.6010, "+256759612083", "Tue-Sat 8:00-16:00"),
]

# (consumer name, item type names, condition, request_type, status, days_ago)
ACTIVITIES = [
    ("Grace Nakato", ["Laptop", "Phone Charger"], Item.Condition.BROKEN, CollectionRequest.Type.PICKUP, CollectionRequest.Status.PROCESSED, 26),
    ("Grace Nakato", ["Dry Cell Battery"], Item.Condition.DAMAGED, CollectionRequest.Type.PICKUP, CollectionRequest.Status.PROCESSED, 12),
    ("Daniel Okello", ["Smartphone", "USB Cable"], Item.Condition.WORKING, CollectionRequest.Type.PICKUP, CollectionRequest.Status.PROCESSED, 20),
    ("Daniel Okello", ["Electric Kettle"], Item.Condition.BROKEN, CollectionRequest.Type.PICKUP, CollectionRequest.Status.ASSIGNED, 2),
    ("Sarah Nansubuga", ["Television", "TV Decoder"], Item.Condition.BROKEN, CollectionRequest.Type.PICKUP, CollectionRequest.Status.PENDING, 1),
    ("Moses Kato", ["Fan", "LED Bulb"], Item.Condition.BROKEN, CollectionRequest.Type.DROPOFF, CollectionRequest.Status.PROCESSED, 9),
    ("Moses Kato", ["Microwave Oven"], Item.Condition.WORKING, CollectionRequest.Type.DROPOFF, CollectionRequest.Status.RECEIVED, 1),
    ("Patricia Achieng", ["Feature Phone", "Phone Charger"], Item.Condition.BROKEN, CollectionRequest.Type.PICKUP, CollectionRequest.Status.IN_TRANSIT, 3),
    ("Brian Ssemwogerere", ["Desktop Computer", "Keyboard", "Mouse"], Item.Condition.WORKING, CollectionRequest.Type.PICKUP, CollectionRequest.Status.PENDING, 1),
    ("Josephine Namuli", ["Speaker"], Item.Condition.DAMAGED, CollectionRequest.Type.PICKUP, CollectionRequest.Status.CANCELLED, 8),
    ("Peter Okumu", ["Refrigerator"], Item.Condition.BROKEN, CollectionRequest.Type.DROPOFF, CollectionRequest.Status.REJECTED, 6),
    ("Daniel Okello", ["Headphones"], Item.Condition.WORKING, CollectionRequest.Type.DROPOFF, CollectionRequest.Status.COLLECTED, 1),
]


class Command(BaseCommand):
    help = "Remove demo records and seed realistic users, stations, requests and rewards."

    def add_arguments(self, parser):
        parser.add_argument(
            "--password",
            default=PASSWORD,
            help="Password set for the seeded accounts (default: 12345).",
        )

    @transaction.atomic
    def handle(self, *args, **options):
        call_command("seed_catalogue")
        self._remove_demo_data()
        password = options["password"]

        item_types = {item_type.name: item_type for item_type in ItemType.objects.all()}
        people = {}
        for full_name, phone, role, town, address in PEOPLE:
            user, created = User.objects.get_or_create(
                phone=phone,
                defaults={
                    "full_name": full_name,
                    "role": role,
                    "town": town,
                    "address": address,
                },
            )
            if created:
                user.set_password(password)
                user.save(update_fields=["password"])
                people[full_name] = user
                self.stdout.write(f"Created {role.title()} {full_name} ({phone})")
            else:
                people[full_name] = user

        for name, address, latitude, longitude, phone, hours in DROP_OFFS:
            DropOffPoint.objects.get_or_create(
                name=name,
                defaults={
                    "address": address,
                    "town": "Kansanga",
                    "latitude": latitude,
                    "longitude": longitude,
                    "phone": phone,
                    "opening_hours": hours,
                    "is_active": True,
                },
            )

        if CollectionRequest.objects.exists():
            self.stdout.write("Requests already exist; skipping sample activity.")
            self.stdout.write(self.style.SUCCESS("Realistic data is ready."))
            return

        admin = User.objects.filter(role=User.Role.ADMIN, is_superuser=True).first()
        consumer = people["Grace Nakato"]
        collector_by_town = {}
        for full_name, _phone, role, town, _address in PEOPLE:
            if role == User.Role.COLLECTOR:
                collector_by_town.setdefault(town, people[full_name])
        recycler = people["Catherine Namukasa"]

        for index, (consumer_name, type_names, condition, req_type, status, days_ago) in enumerate(ACTIVITIES):
            owner = people[consumer_name]
            picked_types = [item_types[name] for name in type_names if name in item_types]
            if not picked_types:
                continue
            request_obj = CollectionRequest.objects.create(
                consumer=owner,
                request_type=req_type,
                status=status,
                pickup_address=owner.address if req_type == CollectionRequest.Type.PICKUP else "",
                dropoff_point=DropOffPoint.objects.order_by("id").first() if req_type == CollectionRequest.Type.DROPOFF else None,
                consumer_note="Please collect from the main gate." if req_type == CollectionRequest.Type.PICKUP else "",
            )
            items = [
                Item.objects.create(
                    consumer=owner,
                    item_type=item_type,
                    quantity=1,
                    condition=condition,
                )
                for item_type in picked_types
            ]
            request_obj.items.set(items)
            collector = collector_by_town.get(owner.town) or people["James Mugisha"]
            recycler_actor = recycler
            self._build_history(
                request_obj,
                owner,
                collector,
                recycler_actor,
                admin,
                status,
                days_ago,
                index,
            )
            # Spread creation dates so the activity feed looks natural.
            created = timezone.now() - timedelta(days=days_ago, hours=(index * 3) % 12)
            CollectionRequest.objects.filter(pk=request_obj.pk).update(
                created_at=created, updated_at=created + timedelta(hours=6)
            )
            for event in request_obj.events.order_by("id"):
                RequestEvent.objects.filter(pk=event.pk).update(
                    created_at=created + timedelta(minutes=event.id % 90)
                )

        self._create_messages(people)
        self._create_redemptions(people, admin)
        self.stdout.write(self.style.SUCCESS("Realistic data is ready."))

    def _remove_demo_data(self):
        demo_users = User.objects.filter(phone__startswith=DEMO_PHONE_PREFIX)
        deleted_users = demo_users.count()
        if deleted_users:
            demo_users.delete()
            self.stdout.write(f"Removed {deleted_users} demo account(s) and their records.")
        demo_category = Category.objects.filter(slug=DEMO_CATEGORY_SLUG).first()
        if demo_category is not None:
            if demo_category.name.startswith("EcoTrace Demo"):
                demo_category.delete()
                self.stdout.write("Removed the demo category.")

    def _build_history(self, request_obj, owner, collector, recycler, admin, status, days_ago, index):
        S = CollectionRequest.Status
        add = lambda s, note, actor: RequestEvent.objects.create(
            request=request_obj, status=s, note=note, actor=actor
        )
        add(S.PENDING, "Collection request created", owner)
        if status == S.PENDING:
            return
        if status == S.CANCELLED:
            add(S.CANCELLED, "Cancelled by consumer", owner)
            return
        if status == S.REJECTED:
            add(S.ASSIGNED, f"Claimed by {collector.full_name}", collector)
            request_obj.assigned_collector = collector
            request_obj.measured_weight_kg = Decimal("12.50")
            request_obj.reward_credited = False
            request_obj.save(update_fields=["assigned_collector", "measured_weight_kg", "reward_credited"])
            add(S.COLLECTED, "Pickup confirmed by the consumer.", collector)
            add(S.IN_TRANSIT, "Items loaded for delivery to the facility.", collector)
            add(S.RECEIVED, "Received items at the facility", recycler)
            ProcessingRecord.objects.create(
                request=request_obj,
                recycler=recycler,
                items_expected=request_obj.items.count(),
                items_received=request_obj.items.count(),
                method=ProcessingRecord.Method.RECYCLING,
                notes="Compressor and insulation rejected during intake inspection.",
            )
            add(S.REJECTED, "Unit is not safe to process; rejected at intake", recycler)
            return
        # Every remaining status has been claimed by a collector.
        request_obj.assigned_collector = collector
        request_obj.save(update_fields=["assigned_collector"])
        add(S.ASSIGNED, f"Claimed by {collector.full_name}", collector)
        weight = Decimal("4.20") + Decimal(str(index % 5)) * Decimal("1.35")
        request_obj.measured_weight_kg = weight
        if status == S.ASSIGNED:
            return
        all_collected = {S.COLLECTED, S.IN_TRANSIT, S.RECEIVED, S.PROCESSED}
        if status not in all_collected:
            return
        request_obj.save(update_fields=["measured_weight_kg"])
        add(S.COLLECTED, f"Collector measured {weight} kg of e-waste.", collector)
        if status == S.COLLECTED:
            return
        add(S.IN_TRANSIT, "Items loaded for delivery to the facility.", collector)
        if status == S.IN_TRANSIT:
            return
        expected = sum(item.quantity for item in request_obj.items.all())
        ProcessingRecord.objects.create(
            request=request_obj,
            recycler=recycler,
            items_expected=expected,
            items_received=expected,
            method=ProcessingRecord.Method.RECYCLING,
        )
        add(S.RECEIVED, f"Received {expected} of {expected} items at facility", recycler)
        if status == S.RECEIVED:
            return

        # PROCESSED: award points, issue certificate, notify the consumer.
        policy = get_reward_policy()
        percent = (
            policy.pickup_points_percent
            if request_obj.request_type == CollectionRequest.Type.PICKUP
            else policy.dropoff_points_percent
        )
        base_points = sum(item.points for item in request_obj.items.all())
        points = int(
            (Decimal(base_points) * Decimal(percent) / Decimal(100)).quantize(
                Decimal("1"), rounding=ROUND_HALF_UP
            )
        )
        wallet = get_or_create_wallet(owner)
        if points:
            wallet.credit_points(points, f"Reward for disposal {request_obj.reference}", request=request_obj)
        request_obj.reward_credited = True
        request_obj.points_earned = points
        request_obj.status = S.PROCESSED
        request_obj.save(update_fields=["reward_credited", "points_earned", "status"])
        labels = ", ".join(
            sorted({f"{item.item_type.name} x{item.quantity}" for item in request_obj.items.all()})
        )
        Certificate.objects.get_or_create(
            request=request_obj,
            defaults={"issued_to": owner, "summary": labels[:255]},
        )
        add(
            S.PROCESSED,
            f"Disposal verified; {points} points credited for {weight} kg of collected e-waste.",
            recycler,
        )
        Notification.objects.create(
            user=owner,
            request_id=request_obj.id,
            title=f"Disposal verified: {request_obj.reference}",
            body=(
                f"Thank you! {weight} kg of e-waste was collected. {points} points were "
                "credited to your rewards wallet and a disposal certificate was issued."
            ),
        )

    def _create_messages(self, people):
        pairs = [
            ("Grace Nakato", "James Mugisha", "Good morning, I will be home after 10am for the pickup."),
            ("James Mugisha", "Grace Nakato", "Noted. I will collect the laptop and charger then."),
            ("Daniel Okello", "Esther Akello", "The kettle is packed and ready at the gate."),
        ]
        for sender_name, recipient_name, body in pairs:
            sender = people[sender_name]
            recipient = people[recipient_name]
            StakeholderMessage.objects.get_or_create(
                sender=sender, recipient=recipient, body=body
            )

    def _create_redemptions(self, people, admin):
        if Redemption.objects.exists():
            return
        grace = people["Grace Nakato"]
        wallet = get_or_create_wallet(grace)
        if wallet.points_balance >= 1000:
            wallet.debit_points(1000, "Points redemption requested")
            Redemption.objects.create(
                user=grace,
                amount=Decimal("1000.00"),
                points_redeemed=1000,
                method=Redemption.Method.MOBILE_MONEY,
                destination=grace.phone,
                status=Redemption.Status.PENDING,
            )
        daniel = people["Daniel Okello"]
        wallet = get_or_create_wallet(daniel)
        if wallet.points_balance >= 1000:
            wallet.debit_points(1000, "Points redemption requested")
            Redemption.objects.create(
                user=daniel,
                amount=Decimal("1000.00"),
                points_redeemed=1000,
                method=Redemption.Method.AIRTIME,
                destination=daniel.phone,
                status=Redemption.Status.PAID,
                handled_by=admin,
                handled_at=timezone.now() - timedelta(days=3),
            )
