from datetime import datetime, timezone
from uuid import uuid4

from fastapi import FastAPI, HTTPException
from pydantic import BaseModel, Field

app = FastAPI(title="ShopSphere Orders Service", version="1.0.0")
ORDERS = {}

class OrderRequest(BaseModel):
    customer_id: str = Field(min_length=1, max_length=80)
    product_id: str = Field(min_length=1, max_length=40)
    quantity: int = Field(gt=0, le=20)

@app.get("/health")
def health():
    return {"status": "healthy", "service": "orders"}

@app.post("/orders", status_code=201)
def create_order(request: OrderRequest):
    order_id = str(uuid4())
    order = {
        "order_id": order_id,
        **request.model_dump(),
        "status": "PLACED",
        "created_at": datetime.now(timezone.utc).isoformat(),
    }
    ORDERS[order_id] = order
    return order

@app.get("/orders/{order_id}")
def get_order(order_id: str):
    order = ORDERS.get(order_id)
    if order is None:
        raise HTTPException(status_code=404, detail="Order not found")
    return order
