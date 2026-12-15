# Olist E-commerce Analysis: Sales, Delivery and Customers

> A business analysis of about 100,000 orders from a Brazilian online marketplace: what drives revenue, what hurts customer reviews, and which customers are worth keeping.

## Problem

Olist connects small sellers to large Brazilian marketplaces. Its order data covers sales, delivery dates, payments and customer reviews. This project answers questions a commercial or operations manager would ask: is the business still growing, which categories matter, does late delivery cost goodwill, and do customers come back?

## Data

- **Source:** [Brazilian E-Commerce Public Dataset by Olist](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce) on Kaggle (CC BY-NC-SA 4.0)
- **Size:** 99,441 orders, 112,650 order items, 96,096 customers, 3,095 sellers, 9 CSV files
- **Period:** September 2016 to October 2018
- **Scope used here:** delivered orders purchased from January 2017 to August 2018 (96,211 orders). The months before and after have very few orders (324 in October 2016, 16 or fewer in each of the others).
- **Money:** Brazilian reais (BRL). "Revenue" means product sales, excluding freight.
- **Known issues:**
  - `customer_id` is new for every order. `customer_unique_id` identifies the person, so it's used for repeat purchases.
  - 775 orders have no items. Almost all of them were cancelled or unavailable, so they fall outside the delivered scope.
  - 610 products have no category ("unknown"), and two categories have no English translation.
  - The estimated delivery date has no time of day, so lateness is measured in whole days.

> The raw data is not included in this repository. Download it from Kaggle and unzip the CSVs into `data/raw/`.

## Approach

1. **Loading** (`src/load_data.py`): load the 8 CSVs used into SQLite, translate category names, and build an `order_facts` table with one row per order (value, freight, payment, delivery time, late flag, review score).
2. **Questions in SQL** (`sql/queries.sql`): data checks plus one query per business question.
3. **Analysis** (`notebooks/01_analysis.ipynb`): the same questions in pandas, with charts, cohort retention and RFM segmentation.

## Questions explored

1. How did monthly revenue and orders grow?
2. Which product categories bring in the most revenue?
3. Does late delivery hurt review scores?
4. Which states have the slowest and latest deliveries?
5. How many customers come back?
6. Which customer segments (RFM) drive revenue?
7. How do customers pay?
8. Which categories are growing fastest?

## Key findings

1. **Growth has stalled.** Revenue for January to August 2018 was 7.2 million BRL, up 141% on the same months of 2017. But almost all the growth happened in 2017: since January 2018 monthly revenue has stayed between about 830,000 and 980,000 BRL. Black Friday (November 2017) brought 63% more orders than October.

![Monthly revenue](reports/monthly_revenue.png)

2. **Late orders get much worse reviews.** About 7% of orders arrive after the estimated date. Orders delivered on time average 4.3 stars; orders 1–7 days late average 2.7, and orders 8 or more days late average 1.7, with 79% of them rated 1 or 2 stars.

![Delivery vs reviews](reports/delivery_vs_reviews.png)

3. **Delivery estimates are cautious.** The median order arrives 12 days before its estimated date, and the median delivery takes 10 days.
4. **Rio de Janeiro is the problem market.** São Paulo has 42% of orders, 9-day average deliveries and 4.5% late. Rio de Janeiro is the second-largest market (13% of orders) but 12% of its orders are late, and it has the lowest average review of the five largest states. Northern states wait 18 to 30 days and pay 20–28% of the order value in freight, against 14% in São Paulo.

   Across the 27 states, the share of late orders tracks review scores far more closely (correlation −0.89) than delivery time does (−0.46): Amapá and Amazonas wait over 26 days but rarely miss their estimate and still average 4.2 stars, while Alagoas waits about as long, misses one estimate in five and averages 3.9. In this data, missing the estimate matters more for reviews than how long the delivery takes.
5. **Almost nobody comes back.** Only 3.0% of customers ordered more than once in 20 months, bringing in 5.5% of revenue. In every monthly cohort, fewer than 1% of new customers order again in any later month.
6. **A third of customers bring in two thirds of revenue.** Big spenders (top third by spend: 128 BRL or more, average about 300 BRL) are 31% of customers and 66% of revenue. About 9,700 of them last ordered within the final five months of the data (April to August 2018).

![RFM segments](reports/rfm_segments.png)

7. **Revenue is spread across categories.** The top 10 of 74 categories make up 62% of revenue, led by health & beauty (9.3%) and watches & gifts (8.8%). Watches & gifts has the highest average item price of the top 10 (about 199 BRL).

![Top categories](reports/top_categories.png)

8. **The leaders are pulling ahead.** Comparing January–August 2018 with the same months of 2017 (all categories +141%), 6 of the 17 categories with at least 50,000 BRL of 2017 revenue grew faster than the business overall. Health & beauty (+210%) and watches & gifts (+242%) added the most revenue (512,000 and 487,000 BRL), while baby grew fastest (+269%) from a smaller base. Bed, bath & table (+109%) lost its place as the largest category, and cool stuff almost stalled (+10%). The three construction tools categories (construction, lights and safety) went from about 4,000 BRL to 190,000 BRL together.

![Category growth](reports/category_growth.png)

9. **Expensive orders are paid in instalments.** Credit cards pay for 77% of orders and boleto (a bank payment slip) for 20%. Two thirds of card orders are split into instalments, and orders paid in 7 or more instalments average 334 BRL, against 101 BRL for single payments. The difference is the price of the items, not the number: about 276 BRL per item against 76, with 1.2 and 1.1 items per order. The data can't show whether instalments lead customers to buy dearer items, or whether people simply spread the cost of expensive ones.

## Dashboard

An interactive Power BI dashboard summarises the analysis: KPIs, the monthly revenue trend, reviews by delivery timing, the top 10 categories and late deliveries by state, with filters for order date and payment method.

![Power BI dashboard](dashboard/screenshots/overview.png)

- [Dashboard as PDF](dashboard/olist_dashboard.pdf)
- [`dashboard/olist_dashboard.pbix`](dashboard/olist_dashboard.pbix): open it in Power BI Desktop (free, Windows) to use the filters and click through the charts. To rebuild its data, run `python src/export_dashboard.py`.

## Recommendations

1. **Cut late deliveries, starting with Rio de Janeiro.** It combines a large market with a high late rate, and late orders are far more likely to get 1 or 2 stars: 49% of orders 1–7 days late and 79% of those 8 or more days late, against 9% of orders on time.
2. **Test a retention offer for recent big spenders.** With 3% repeat customers, growth depends on new customers. The 9,700 recent big spenders are the natural group for a first test.
3. **Keep instalments available on expensive items.** 69% of orders in the top third by value (147 BRL or more) are paid in instalments. Whether showing them more prominently raises spending would need an A/B test.
4. **Test tighter delivery estimates.** Most orders arrive well before the promised date, and a shorter promise may convert better. The data can't show this, so it needs an A/B test.

## Project structure

```
olist-ecommerce-analysis/
├── README.md
├── requirements.txt
├── data/
│   ├── raw/            # Kaggle CSVs (not committed)
│   └── processed/      # olist.db and dashboard CSVs, built by src/ (not committed)
├── dashboard/
│   ├── olist_dashboard.pbix
│   ├── olist_dashboard.pdf
│   └── screenshots/overview.png
├── notebooks/
│   └── 01_analysis.ipynb
├── sql/
│   └── queries.sql
├── src/
│   ├── load_data.py
│   └── export_dashboard.py
└── reports/            # charts used in this README
    ├── category_growth.png
    ├── delivery_vs_reviews.png
    ├── monthly_revenue.png
    ├── rfm_segments.png
    └── top_categories.png
```

## How to run

```bash
git clone https://github.com/Botshel05/olist-ecommerce-analysis
cd olist-ecommerce-analysis
python -m venv .venv
source .venv/bin/activate        # Windows: .venv\Scripts\activate
pip install -r requirements.txt
# download the dataset and unzip the CSVs into data/raw/
python src/load_data.py          # writes data/processed/olist.db
python src/export_dashboard.py   # writes the CSVs used by the Power BI dashboard
jupyter notebook notebooks/01_analysis.ipynb
```

## Tools

Python (pandas, matplotlib), SQL (SQLite), Power BI (DAX), Jupyter, Git.

## Limitations

- This is a public sample from one marketplace, with anonymised IDs and no marketing, traffic or cost data. The findings show associations, not causes; for example, late orders get worse reviews, but other problems with the same orders may also play a part.
- Revenue excludes freight and is not adjusted for inflation.
- RFM scores use thirds of the customer base. Frequency is 1 for 97% of customers, so repeat buyers form their own segment instead of a frequency score.
- Review scores are only available for customers who left a review (99% of orders).

## Author

**Botshelo Malatji** | Computer Science | [LinkedIn](https://www.linkedin.com/in/botshelo-malatji-9b62912b0)
