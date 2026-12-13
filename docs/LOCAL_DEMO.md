# Local demo (no AWS charges)

Requirements: Docker Desktop with Docker Compose.

Start:
```bash
docker compose up --build -d
```

Check health:
```bash
curl http://localhost:8001/health
curl http://localhost:8002/health
```

List products:
```bash
curl http://localhost:8001/products
```

Create an order:
```bash
curl -X POST http://localhost:8002/orders \
  -H 'Content-Type: application/json' \
  -d '{"customer_id":"demo-user","product_id":"SKU-1001","quantity":2}'
```

Copy the returned order_id and retrieve it:
```bash
curl http://localhost:8002/orders/<ORDER_ID>
```

Stop:
```bash
docker compose down
```

Orders are stored in memory for this demo and are lost when the container restarts. No payment is processed.
