from importlib.util import module_from_spec, spec_from_file_location
from pathlib import Path

from fastapi.testclient import TestClient

ROOT = Path(__file__).resolve().parents[1]


def load_service(name: str, relative_path: str):
    spec = spec_from_file_location(name, ROOT / relative_path)
    module = module_from_spec(spec)
    assert spec.loader is not None
    spec.loader.exec_module(module)
    return module


def test_catalog_service():
    catalog = load_service("shopsphere_catalog_test", "services/catalog/main.py")
    client = TestClient(catalog.app)

    health = client.get("/health")
    assert health.status_code == 200
    assert health.json() == {"status": "healthy", "service": "catalog"}

    products = client.get("/products")
    assert products.status_code == 200
    assert products.json()["count"] == 3
    assert products.json()["items"][0]["id"] == "SKU-1001"

    assert client.get("/products/SKU-1001").json()["name"] == "Wireless Headphones"
    assert client.get("/products/NOT-A-SKU").status_code == 404


def test_orders_service_create_read_and_validate():
    orders = load_service("shopsphere_orders_test", "services/orders/main.py")
    orders.ORDERS.clear()
    client = TestClient(orders.app)

    health = client.get("/health")
    assert health.status_code == 200
    assert health.json() == {"status": "healthy", "service": "orders"}

    created = client.post(
        "/orders",
        json={"customer_id": "demo-user", "product_id": "SKU-1001", "quantity": 2},
    )
    assert created.status_code == 201
    order = created.json()
    assert order["status"] == "PLACED"
    assert order["quantity"] == 2

    retrieved = client.get(f"/orders/{order['order_id']}")
    assert retrieved.status_code == 200
    assert retrieved.json() == order

    assert client.post(
        "/orders",
        json={"customer_id": "demo-user", "product_id": "SKU-1001", "quantity": 0},
    ).status_code == 422
    assert client.get("/orders/does-not-exist").status_code == 404
