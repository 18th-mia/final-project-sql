-- SQLite 3.25+; import the two source CSVs as customer_info and transactions_info.
-- Twelve calendar months [2015-06-01, 2016-06-01). Receipt = check/client/month.
DROP VIEW IF EXISTS receipts;
CREATE VIEW receipts AS
WITH x AS (SELECT substr(date_new,7,4)||'-'||substr(date_new,4,2)||'-'||substr(date_new,1,2) AS month,
                    ID_client AS client_id, Id_check AS check_id, CAST(Sum_payment AS REAL) AS payment
           FROM transactions_info)
SELECT month,client_id,check_id,SUM(payment) AS amount
FROM x WHERE month >= '2015-06-01' AND month < '2016-06-01'
GROUP BY month,client_id,check_id;
DROP VIEW IF EXISTS enriched;
CREATE VIEW enriched AS
SELECT r.*,CASE WHEN upper(trim(c.Gender)) IN ('M','F') THEN upper(trim(c.Gender)) ELSE 'NA' END AS gender,
       CASE WHEN c.Age IS NULL OR trim(c.Age)='' OR trim(c.Age)='NA' THEN 'NA'
            ELSE printf('%d-%d',CAST(c.Age AS INTEGER)/10*10,CAST(c.Age AS INTEGER)/10*10+9) END AS age_group,
       substr(r.month,1,4)||'-Q'||(1+(CAST(substr(r.month,6,2) AS INTEGER)-1)/3) AS quarter
FROM receipts r LEFT JOIN customer_info c ON c.Id_client=r.client_id;

-- 01_continuous_clients
SELECT client_id, COUNT(DISTINCT month) AS active_months, ROUND(AVG(amount),2) AS average_receipt,
ROUND(SUM(amount)/12.0,2) AS average_monthly_spend, COUNT(*) AS operations, ROUND(SUM(amount),2) AS annual_spend
FROM receipts GROUP BY client_id HAVING COUNT(DISTINCT month)=12 ORDER BY client_id;

-- 02_monthly
WITH m AS (SELECT month,COUNT(*) AS operations,COUNT(DISTINCT client_id) AS clients,
SUM(amount) AS spend,AVG(amount) AS avg_receipt FROM receipts GROUP BY month)
SELECT month,operations,clients,ROUND(avg_receipt,2) AS average_receipt,
ROUND(1.0*operations/clients,2) AS avg_operations_per_client,
ROUND(AVG(operations) OVER (),2) AS avg_monthly_operations_year,
ROUND(AVG(clients) OVER (),2) AS avg_monthly_clients_year,ROUND(spend,2) AS spend,
ROUND(100.0*operations/SUM(operations) OVER (),2) AS operations_pct_year,
ROUND(100.0*spend/SUM(spend) OVER (),2) AS spend_pct_year FROM m ORDER BY month;

-- 03_gender
WITH m AS (SELECT month,gender,COUNT(DISTINCT client_id) AS customers,SUM(amount) AS spend
FROM enriched GROUP BY month,gender)
SELECT month,gender,customers,ROUND(100.0*customers/SUM(customers) OVER(PARTITION BY month),2) AS customers_pct,
ROUND(spend,2) AS spend,ROUND(100.0*spend/SUM(spend) OVER(PARTITION BY month),2) AS spend_pct
FROM m ORDER BY month,gender;

-- 04_age_annual
WITH a AS (SELECT age_group,COUNT(DISTINCT client_id) AS clients,COUNT(*) AS operations,SUM(amount) AS spend FROM enriched GROUP BY age_group)
SELECT age_group,clients,operations,ROUND(spend,2) AS total_spend,ROUND(spend/operations,2) AS average_receipt,
ROUND(100.0*operations/SUM(operations) OVER(),2) AS operations_pct,
ROUND(100.0*spend/SUM(spend) OVER(),2) AS spend_pct FROM a ORDER BY age_group;

-- 05_age_quarterly
WITH months AS (SELECT quarter,COUNT(DISTINCT month) AS covered_months FROM enriched GROUP BY quarter),
q AS (SELECT quarter,age_group,COUNT(DISTINCT client_id) AS clients,COUNT(*) AS operations,SUM(amount) AS spend
FROM enriched GROUP BY quarter,age_group)
SELECT q.quarter,age_group,covered_months,clients,operations,ROUND(spend,2) AS spend,
ROUND(spend/operations,2) AS average_receipt,ROUND(1.0*operations/covered_months,2) AS avg_monthly_operations,
ROUND(spend/covered_months,2) AS avg_monthly_spend,ROUND(spend/clients,2) AS avg_spend_per_client,
ROUND(100.0*operations/SUM(operations) OVER(PARTITION BY q.quarter),2) AS operations_pct,
ROUND(100.0*spend/SUM(spend) OVER(PARTITION BY q.quarter),2) AS spend_pct
FROM q JOIN months m ON q.quarter=m.quarter ORDER BY q.quarter,age_group;

-- 06_control
SELECT COUNT(*) AS operations,ROUND(SUM(amount),2) AS spend,COUNT(DISTINCT client_id) AS active_clients,
MIN(month) AS first_month, MAX(month) AS last_month FROM receipts;
