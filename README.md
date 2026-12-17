# RealRate Analytics

End-to-end analytics of a review platform for establishments and staff in Ukraine: synthetic data generation, exploratory analysis in Python, and an interactive Power BI dashboard.

> The data is synthetic and was generated for this portfolio project (a team project, where I was responsible for data creation, analysis and the dashboard).

## Project goal

To understand how users find the platform, move through the funnel to leaving a review, come back over time, and how establishments and staff are rated. The project also evaluates an A/B test of the "Leave a review" button.

## Data

- Period: 2024-01-01 to 2026-11-23 (November 2026 is incomplete)
- 100,500 sessions, 38,909 visitors, 425,759 events (after cleaning)
- 4,022 reviews, 157 establishments, 477 staff members, 12 cities
- 7 tables stored in PostgreSQL

## Repository structure

1. [database](database): PostgreSQL schema and the Python script that generates the synthetic data.
2. [notebooks](notebooks): the full analysis in Python (data cleaning, traffic, funnel, retention, churn, reviews, A/B test) and the final report.
3. [powerbi](powerbi): the Power BI dashboard (4 pages: Overview, Traffic & funnel, Establishments, Retention & A/B).
4. [docs](docs): supporting documents, including the A/B test report.

## Key findings

- **Audience growth:** monthly active visitors (MAU) grew from 506 (January 2024) to 5,593 (October 2026).
- **Funnel:** 13.1% of sessions with a view click "Leave a review", and 35.1% of those submit a review.
- **Retention:** on average, 4.2% of visitors return in the month after their first visit, rising to 7.2% in month 11.
- **Potential churn:** 40.73% of visitors who first appeared at least 365 days before the end of the data have been inactive for more than 365 days. This is potential, not confirmed, churn.
- **Ratings:** 74% of reviews are 4 or 5 stars, with an average of 4.00. Restaurants rate highest (4.25), then hospitals (3.92) and supermarkets (3.64).
- **A/B test:** the CTR of the button was 21.95% (A) vs 20.88% (B), p = 0.288. No statistically significant difference, so the current design stays.

## Methodology notes

- MAU is counted by visitors with at least one event in the month.
- Retention is cohort-based (cohorts January 2024 – October 2025, months 1–11 after the first visit).
- Churn is measured only among visitors observed for at least as long as the inactivity threshold.
- Establishments are ranked with a Bayesian average to avoid unreliable ratings from very few reviews.
- The A/B test uses a two-proportion z-test.

## Tools

PostgreSQL, Python (pandas, SQLAlchemy, SciPy/statsmodels), Power BI.
