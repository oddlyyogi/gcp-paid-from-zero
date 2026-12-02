SELECT * FROM `bigquery-public-data.wikipedia.pageviews_2024`
WHERE datehour >= '2024-01-01'
  AND title = 'Google_Cloud_Platform' LIMIT 10
