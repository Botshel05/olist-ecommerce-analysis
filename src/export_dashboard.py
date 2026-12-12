"""Export dashboard-ready CSVs from data/processed/olist.db.

Usage:
    python src/export_dashboard.py

Writes to data/processed/:
  * dashboard_orders.csv  one row per delivered order (Jan 2017 - Aug 2018)
  * dashboard_items.csv   one row per item in those orders, with category
In Power BI (dashboard/olist_dashboard.pbix), the two files are related on order_id.
"""
from pathlib import Path
import sqlite3

import pandas as pd

ROOT = Path(__file__).resolve().parents[1]
DB = ROOT / "data" / "processed" / "olist.db"
OUT = ROOT / "data" / "processed"

# Full names let mapping tools place Brazilian states on a map
STATES = {
    "AC": "Acre", "AL": "Alagoas", "AP": "Amapá", "AM": "Amazonas", "BA": "Bahia",
    "CE": "Ceará", "DF": "Distrito Federal", "ES": "Espírito Santo", "GO": "Goiás",
    "MA": "Maranhão", "MT": "Mato Grosso", "MS": "Mato Grosso do Sul",
    "MG": "Minas Gerais", "PA": "Pará", "PB": "Paraíba", "PR": "Paraná",
    "PE": "Pernambuco", "PI": "Piauí", "RJ": "Rio de Janeiro",
    "RN": "Rio Grande do Norte", "RS": "Rio Grande do Sul", "RO": "Rondônia",
    "RR": "Roraima", "SC": "Santa Catarina", "SP": "São Paulo", "SE": "Sergipe",
    "TO": "Tocantins",
}

SCOPE = "order_status = 'delivered' AND purchase_month BETWEEN '2017-01' AND '2018-08'"


def delivery_group(days):
    if pd.isna(days):
        return "No delivery date"
    if days <= -10:
        return "1. 10+ days early"
    if days <= 0:
        return "2. 0-9 days early"
    if days <= 7:
        return "3. 1-7 days late"
    return "4. 8+ days late"


def main():
    con = sqlite3.connect(DB)

    orders = pd.read_sql_query(f"""
        SELECT order_id, customer_unique_id, customer_state, customer_city,
               order_purchase_timestamp, purchase_month,
               n_items, items_value AS revenue, freight_value, payment_value,
               payment_type, installments, delivery_days, days_vs_estimate,
               is_late, review_score
        FROM order_facts WHERE {SCOPE}""", con)
    orders["purchase_date"] = pd.to_datetime(orders.pop("order_purchase_timestamp")).dt.date
    orders["state_name"] = orders["customer_state"].map(STATES)
    orders["country"] = "Brazil"
    orders["delivery_group"] = orders["days_vs_estimate"].map(delivery_group)
    orders["delivery_days"] = orders["delivery_days"].round(1)

    # Repeat customer = more than one delivered order in the window
    counts = orders.groupby("customer_unique_id")["order_id"].transform("count")
    orders["customer_type"] = counts.gt(1).map({True: "Repeat", False: "One-time"})

    items = pd.read_sql_query(f"""
        SELECT i.order_id, i.order_item_id, p.category, i.price, i.freight_value
        FROM order_items i
        JOIN products p ON p.product_id = i.product_id
        JOIN order_facts f ON f.order_id = i.order_id
        WHERE f.order_status = 'delivered'
          AND f.purchase_month BETWEEN '2017-01' AND '2018-08'""", con)
    items["category"] = items["category"].str.replace("_", " ").str.capitalize()
    con.close()

    orders.to_csv(OUT / "dashboard_orders.csv", index=False, encoding="utf-8")
    items.to_csv(OUT / "dashboard_items.csv", index=False, encoding="utf-8")
    print(f"dashboard_orders.csv {len(orders):,} rows")
    print(f"dashboard_items.csv  {len(items):,} rows")


if __name__ == "__main__":
    main()
