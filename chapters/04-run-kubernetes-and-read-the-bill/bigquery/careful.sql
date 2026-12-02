SELECT DATE(datehour) AS day, SUM(views) AS views
FROM `bigquery-public-data.wikipedia.pageviews_2024`
WHERE datehour >= '2024-01-01' AND datehour < '2024-01-02'
  AND wiki = 'en'
  AND title = 'Google_Cloud_Platform'
GROUP BY day
