"""Load the Olist e-commerce CSVs into SQLite and build an order-level fact table.

Usage:
    python src/load_data.py

Reads data/raw/*.csv and writes data/processed/olist.db with:
  * one table per source file (customers, orders, order_items, payments,
    reviews, products, sellers, category_translation)
  * order_facts: one row per order, with value, freight, delivery times,
    late flag and review score already joined
"""
from pathlib import Path
import sqlite3

import pandas as pd

ROOT = Path(__file__).resolve().parents[1]
RAW = ROOT / "data" / "raw"
DB = ROOT / "data" / "processed" / "olist.db"

FILES = {
    "customers": "olist_customers_dataset.csv",
    "orders": "olist_orders_dataset.csv",
    "order_items": "olist_order_items_dataset.csv",
    "payments": "olist_order_payments_dataset.csv",
    "reviews": "olist_order_reviews_dataset.csv",
    "products": "olist_products_dataset.csv",
    "sellers": "olist_sellers_dataset.csv",
    "category_translation": "product_category_name_translation.csv",
}

ORDER_DATES = [
    "order_purchase_timestamp", "order_approved_at",
    "order_delivered_carrier_date", "order_delivered_customer_date",
    "order_estimated_delivery_date",
]


def load_raw():
    tables = {}
    for name, fname in FILES.items():
        path = RAW / fname
        if not path.exists():
            raise FileNotFoundError(f"Missing {path}. Download the dataset into data/raw/ first.")
        # zip-code prefixes keep their leading zeros as text; the translation file has a BOM
        df = pd.read_csv(path, encoding="utf-8-sig",
                         dtype={"customer_zip_code_prefix": str, "seller_zip_code_prefix": str})
        tables[name] = df
        print(f"{name:22s} {df.shape[0]:>8,} rows x {df.shape[1]} cols")
    return tables


def clean(t):
    orders = t["orders"]
    for c in ORDER_DATES:
        orders[c] = pd.to_datetime(orders[c])

    # The source misspells "length"
    t["products"] = t["products"].rename(columns={
        "product_name_lenght": "product_name_length",
        "product_description_lenght": "product_description_length",
    })
    # English category names; two Portuguese names have no translation, so keep them as is
    tr = dict(zip(t["category_translation"]["product_category_name"],
                  t["category_translation"]["product_category_name_english"]))
    p = t["products"]
    p["category"] = p["product_category_name"].map(tr).fillna(p["product_category_name"]).fillna("unknown")
    return t


def build_order_facts(t):
    o = t["orders"].merge(t["customers"], on="customer_id", how="left")

    items = t["order_items"].groupby("order_id").agg(
        n_items=("order_item_id", "count"),
        items_value=("price", "sum"),
        freight_value=("freight_value", "sum"),
        n_sellers=("seller_id", "nunique"),
    )
    # The CSV is not sorted by payment_sequential, so sort first: "first" is then payment 1
    pay = t["payments"].sort_values(["order_id", "payment_sequential"]).groupby("order_id").agg(
        payment_value=("payment_value", "sum"),
        payment_type=("payment_type", "first"),
        installments=("payment_installments", "max"),
    )
    # A few orders have more than one review: average them
    rev = t["reviews"].groupby("order_id").agg(review_score=("review_score", "mean"))

    f = o.join(items, on="order_id").join(pay, on="order_id").join(rev, on="order_id")
    f["purchase_month"] = f["order_purchase_timestamp"].dt.to_period("M").astype(str)
    f["delivery_days"] = (f["order_delivered_customer_date"] - f["order_purchase_timestamp"]).dt.total_seconds() / 86400
    # The estimated date has no time of day, so compare whole calendar days:
    # 0 = delivered on the estimated day, 3 = three days late, -5 = five days early
    f["days_vs_estimate"] = (f["order_delivered_customer_date"].dt.normalize()
                             - f["order_estimated_delivery_date"]).dt.days
    f["is_late"] = (f["days_vs_estimate"] > 0).astype("Int64").where(f["days_vs_estimate"].notna())

    cols = ["order_id", "customer_id", "customer_unique_id", "customer_state", "customer_city",
            "order_status", "order_purchase_timestamp", "purchase_month",
            "order_delivered_customer_date", "order_estimated_delivery_date",
            "n_items", "n_sellers", "items_value", "freight_value", "payment_value",
            "payment_type", "installments", "delivery_days", "days_vs_estimate",
            "is_late", "review_score"]
    return f[cols]


def main():
    t = clean(load_raw())
    facts = build_order_facts(t)

    DB.parent.mkdir(parents=True, exist_ok=True)
    if DB.exists():
        DB.unlink()
    con = sqlite3.connect(DB)
    for name, df in t.items():
        df.to_sql(name, con, index=False)
    facts.to_sql("order_facts", con, index=False)
    con.execute("CREATE INDEX idx_items_order ON order_items(order_id)")
    con.execute("CREATE INDEX idx_facts_cust ON order_facts(customer_unique_id)")
    con.commit()
    con.close()
    print(f"\norder_facts {len(facts):,} rows -> {DB.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
