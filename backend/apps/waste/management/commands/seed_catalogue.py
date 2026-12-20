from django.core.management.base import BaseCommand
from django.db import transaction
from django.utils.text import slugify

from apps.waste.models import Category, ItemType

# (category name, group_by, points_per_item, hazardous)
CATALOGUE = [
    (
        "Mobile Phones & Tablets",
        Category.GroupBy.TYPE,
        [
            ("Smartphone", 3000, False),
            ("Feature Phone", 1000, False),
            ("Tablet", 3500, False),
            ("Phone Screen / Display", 1500, False),
        ],
    ),
    (
        "Computers & Laptops",
        Category.GroupBy.TYPE,
        [
            ("Laptop", 6000, False),
            ("Desktop Computer", 5000, False),
            ("Computer Monitor", 3000, False),
            ("Keyboard", 500, False),
            ("Mouse", 500, False),
            ("Printer", 3000, False),
            ("Scanner", 2500, False),
        ],
    ),
    (
        "Televisions & Screens",
        Category.GroupBy.SIZE,
        [
            ("Television", 4000, False),
            ("LED Screen", 3000, False),
            ("Projector", 4000, False),
            ("TV Decoder", 1000, False),
        ],
    ),
    (
        "Batteries",
        Category.GroupBy.TYPE,
        [
            ("Lithium-ion Battery", 1000, True),
            ("Lead-acid Battery", 1500, True),
            ("Dry Cell Battery", 300, True),
            ("Car Battery", 2500, True),
            ("Button Cell Battery", 200, True),
        ],
    ),
    (
        "Cables & Chargers",
        Category.GroupBy.TYPE,
        [
            ("Phone Charger", 500, False),
            ("Laptop Charger", 1000, False),
            ("USB Cable", 300, False),
            ("Power Cable", 400, False),
            ("Extension Cord / Adapter", 600, False),
        ],
    ),
    (
        "Audio & Music",
        Category.GroupBy.TYPE,
        [
            ("Speaker", 1500, False),
            ("Headphones", 800, False),
            ("Amplifier", 2000, False),
            ("Radio", 1200, False),
            ("Home Theatre System", 3000, False),
        ],
    ),
    (
        "Home Appliances",
        Category.GroupBy.TYPE,
        [
            ("Refrigerator", 5000, False),
            ("Microwave Oven", 3000, False),
            ("Washing Machine", 5000, False),
            ("Electric Kettle", 800, False),
            ("Fan", 1200, False),
            ("Air Conditioner", 6000, False),
            ("Water Heater", 3500, False),
        ],
    ),
    (
        "Lighting",
        Category.GroupBy.TYPE,
        [
            ("LED Bulb", 300, False),
            ("Fluorescent Tube", 400, True),
            ("Light Fitting", 500, False),
        ],
    ),
    (
        "Office Equipment",
        Category.GroupBy.TYPE,
        [
            ("Photocopier", 5000, False),
            ("Shredder", 2500, False),
            ("Landline Phone", 800, False),
        ],
    ),
    (
        "Solar & Power Equipment",
        Category.GroupBy.TYPE,
        [
            ("Solar Panel", 3500, False),
            ("Inverter / Power Supply", 4000, False),
        ],
    ),
    (
        "Electronic Accessories",
        Category.GroupBy.TYPE,
        [
            ("Remote Control", 300, False),
            ("Memory Card / Flash Drive", 400, False),
        ],
    ),
]


class Command(BaseCommand):
    help = "Add the e-waste category and item type catalogue. Safe to re-run."

    @transaction.atomic
    def handle(self, *args, **options):
        categories_created = 0
        item_types_created = 0
        for name, group_by, item_types in CATALOGUE:
            category = Category.objects.filter(name=name).first()
            if category is None:
                base_slug = slugify(name) or "category"
                slug = base_slug
                suffix = 2
                while Category.objects.filter(slug=slug).exists():
                    slug = f"{base_slug}-{suffix}"
                    suffix += 1
                category = Category.objects.create(
                    name=name, slug=slug, group_by=group_by
                )
                categories_created += 1
            for type_name, points, hazardous in item_types:
                _, created = ItemType.objects.get_or_create(
                    category=category,
                    name=type_name,
                    defaults={
                        "points_per_item": points,
                        "hazardous": hazardous,
                    },
                )
                if created:
                    item_types_created += 1
        self.stdout.write(
            f"Catalogue ready: {categories_created} categories and "
            f"{item_types_created} item types added."
        )
