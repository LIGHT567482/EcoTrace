from django.db import migrations, models


class Migration(migrations.Migration):

    dependencies = [
        ("waste", "0006_itemtype_points_per_item"),
    ]

    operations = [
        migrations.AddField(
            model_name="category",
            name="group_by",
            field=models.CharField(
                choices=[
                    ("TYPE", "Type"),
                    ("BRAND", "Brand"),
                    ("SIZE", "Size"),
                    ("MODEL", "Model"),
                    ("MATERIAL", "Material"),
                    ("OTHER", "Other"),
                ],
                default="TYPE",
                max_length=20,
            ),
        ),
        migrations.AddField(
            model_name="category",
            name="group_by_other",
            field=models.CharField(blank=True, max_length=50),
        ),
        migrations.AddField(
            model_name="collectionrequest",
            name="measured_weight_kg",
            field=models.DecimalField(
                blank=True,
                decimal_places=2,
                help_text="Total e-waste weight entered by the collector at collection",
                max_digits=10,
                null=True,
            ),
        ),
        migrations.RemoveField(
            model_name="certificate",
            name="carbon_kg",
        ),
        migrations.RemoveField(
            model_name="collectionrequest",
            name="carbon_kg",
        ),
        migrations.RemoveField(
            model_name="itemtype",
            name="carbon_factor_kg",
        ),
        migrations.RemoveField(
            model_name="itemtype",
            name="reward_ugx",
        ),
        migrations.AlterField(
            model_name="itemtype",
            name="points_per_item",
            field=models.PositiveIntegerField(
                help_text="Base consumer points per item before collection method multiplier"
            ),
        ),
    ]
