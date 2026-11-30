CREATE TABLE orders (
  id bigserial PRIMARY KEY,
  customer text NOT NULL,
  total numeric(10,2) NOT NULL CHECK (total >= 0),
  placed_at timestamptz NOT NULL DEFAULT now()
);
INSERT INTO orders (customer, total)
SELECT 'customer ' || n, (n % 500) + 0.99
FROM generate_series(1, 100000) AS n;
