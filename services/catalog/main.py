from fastapi import FastAPI, HTTPException

app = FastAPI(title="ShopSphere Catalog Service", version="1.0.0")

PRODUCTS = [
    {"id": "SKU-1001", "name": "Wireless Headphones", "price": 2499.0, "stock": 35},
    {"id": "SKU-1002", "name": "Mechanical Keyboard", "price": 3999.0, "stock": 18},
    {"id": "SKU-1003", "name": "USB-C Hub", "price": 1599.0, "stock": 52},
]

@app.get("/health")
def health():
    return {"status": "healthy", "service": "catalog"}

@app.get("/products")
def list_products():
    return {"items": PRODUCTS, "count": len(PRODUCTS)}

@app.get("/products/{product_id}")
def get_product(product_id: str):
    for product in PRODUCTS:
        if product["id"] == product_id:
            return product
    raise HTTPException(status_code=404, detail="Product not found")
