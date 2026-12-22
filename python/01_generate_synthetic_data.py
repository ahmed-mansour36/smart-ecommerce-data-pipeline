"""Generate the synthetic e-commerce dataset for the Smart E-Commerce Data Pipeline.

Builds eleven CSV files with Faker, numpy and random: customers, categories,
products, addresses, orders, order_items, payments, shipping, reviews, carts
and cart_items. Every generator is seeded at 42, so a run is reproducible.

The files are written into the current working directory, one CSV per table.
"""
import pandas as pd
import numpy as np
import random
from faker import Faker

fake = Faker()
Faker.seed(42)
np.random.seed(42)
random.seed(42)

fake.add_provider("faker.providers.commerce")

categories_list = [
    "Electronics", "Clothing", "Home", "Sports", "Books", "Toys", 
    "Health", "Beauty", "Automotive", "Food", "Jewelry", "Office"
]

product_types = ["Laptop", "Phone", "Shirt", "Shoes", "Bag", "Watch", "Book", "Headphones", "Table", "Chair"]

# -----------------------------
# 1. Customers (10,000)
# -----------------------------
n_customers = 10000
customers = pd.DataFrame({
    "customer_id": np.arange(1, n_customers+1),
    "first_name": [fake.first_name() for _ in range(n_customers)],
    "last_name": [fake.last_name() for _ in range(n_customers)],
    "email": [fake.first_name().lower() + str(i) + "@gmail.com" for i in range(n_customers)],
    "phone_number": [fake.phone_number() for _ in range(n_customers)],
    "gender": np.random.choice(["M", "F"], size=n_customers),
    "birth_date": [fake.date_of_birth(minimum_age=18, maximum_age=70) for _ in range(n_customers)],
    "join_date": [fake.date_between(start_date="-5y", end_date="today") for _ in range(n_customers)],
    "country": [fake.country() for _ in range(n_customers)],
    "city": [fake.city() for _ in range(n_customers)],
    "zip_code": [fake.postcode() for _ in range(n_customers)]
})

# -----------------------------
# 2. Categories (50–100)
# -----------------------------
n_categories = random.randint(50, 100)
categories = pd.DataFrame({
    "category_id": np.arange(1, n_categories+1),
    "category_name": [random.choice(categories_list) for _ in range(n_categories)],
    "parent_category_id": [random.choice([None] + list(range(1, n_categories+1))) for _ in range(n_categories)]
})

# -----------------------------
# 3. Products (5,000)
# -----------------------------
n_products = 5000
products = pd.DataFrame({
    "product_id": np.arange(1, n_products+1),
    "SKU": [f"SKU-{i:05d}" for i in range(1, n_products+1)],
    "product_name": [random.choice(product_types) + " " + str(random.randint(100, 999)) for _ in range(n_products)],
    "description": [fake.catch_phrase() for _ in range(n_products)],
    "category_id": np.random.choice(categories["category_id"], n_products),
    "brand": [fake.company() for _ in range(n_products)],
    "price": np.round(np.random.uniform(5, 500, n_products), 2),
    "stock_quantity": np.random.randint(0, 1000, n_products),
    "created_at": [fake.date_between(start_date="-5y", end_date="today") for _ in range(n_products)]
})

# -----------------------------
# 4. Addresses (20,000)
# -----------------------------
n_addresses = 20000
addresses = pd.DataFrame({
    "address_id": np.arange(1, n_addresses+1),
    "customer_id": np.random.choice(customers["customer_id"], n_addresses),
    "street": [fake.street_address() for _ in range(n_addresses)],
    "city": [fake.city() for _ in range(n_addresses)],
    "state": [fake.state() for _ in range(n_addresses)],
    "country": [fake.country() for _ in range(n_addresses)],
    "zip_code": [fake.postcode() for _ in range(n_addresses)],
    "type": np.random.choice(["billing", "shipping"], size=n_addresses)
})

# -----------------------------
# 5. Orders (50,000)
# -----------------------------
n_orders = 50000
order_dates = [fake.date_between(start_date="-3y", end_date="today") for _ in range(n_orders)]
orders = pd.DataFrame({
    "order_id": np.arange(1, n_orders+1),
    "customer_id": np.random.choice(customers["customer_id"], n_orders),
    "order_date": order_dates,
    "status": np.random.choice(["pending", "shipped", "delivered", "cancelled"], size=n_orders, p=[0.1, 0.3, 0.5, 0.1]),
    "shipping_address_id": np.random.choice(addresses["address_id"], n_orders),
    "total_amount": np.round(np.random.uniform(20, 2000, n_orders), 2)
})

# -----------------------------
# 6. Order_Items (200,000)
# -----------------------------
n_order_items = 200000
order_items = pd.DataFrame({
    "order_item_id": np.arange(1, n_order_items+1),
    "order_id": np.random.choice(orders["order_id"], n_order_items),
    "product_id": np.random.choice(products["product_id"], n_order_items),
    "quantity": np.random.randint(1, 6, n_order_items)
})
order_items["unit_price"] = products.set_index("product_id").loc[order_items["product_id"], "price"].values
order_items["total_price"] = order_items["quantity"] * order_items["unit_price"]

# -----------------------------
# 7. Payments (50,000)
# -----------------------------
payments = pd.DataFrame({
    "payment_id": np.arange(1, n_orders+1),
    "order_id": orders["order_id"],
    "payment_date": orders["order_date"],
    "payment_method": np.random.choice(["credit_card", "PayPal", "COD"], n_orders),
    "amount": orders["total_amount"],
    "status": np.random.choice(["paid", "failed", "refunded"], n_orders, p=[0.8, 0.15, 0.05])
})

# -----------------------------
# 8. Shipping (50,000)
# -----------------------------
shipping_dates = [fake.date_between(start_date=od, end_date="+5d") for od in order_dates]
delivery_dates = [fake.date_between(start_date=sd, end_date="+10d") for sd in shipping_dates]
shipping = pd.DataFrame({
    "shipping_id": np.arange(1, n_orders+1),
    "order_id": orders["order_id"],
    "shipping_address_id": orders["shipping_address_id"],
    "shipping_date": shipping_dates,
    "delivery_date": delivery_dates,
    "carrier": np.random.choice(["DHL", "FedEx", "Local Courier"], n_orders),
    "tracking_number": [fake.uuid4() for _ in range(n_orders)],
    "status": np.random.choice(["in_transit", "delivered", "pending"], n_orders)
})

# -----------------------------
# 9. Reviews (30,000)
# -----------------------------
n_reviews = 30000
reviews = pd.DataFrame({
    "review_id": np.arange(1, n_reviews+1),
    "product_id": np.random.choice(products["product_id"], n_reviews),
    "customer_id": np.random.choice(customers["customer_id"], n_reviews),
    "rating": np.random.randint(1, 6, n_reviews),
    "comment": [fake.sentence(nb_words=12) for _ in range(n_reviews)],
    "review_date": [fake.date_between(start_date="-3y", end_date="today") for _ in range(n_reviews)]
})

# -----------------------------
# 10. Cart (5,000) & Cart_Items (15,000)
# -----------------------------
n_carts = 5000
carts = pd.DataFrame({
    "cart_id": np.arange(1, n_carts+1),
    "customer_id": np.random.choice(customers["customer_id"], n_carts),
    "created_at": [fake.date_between(start_date="-2y", end_date="today") for _ in range(n_carts)],
    "status": np.random.choice(["active", "abandoned", "checked_out"], n_carts, p=[0.6, 0.3, 0.1])
})

n_cart_items = 15000
cart_items = pd.DataFrame({
    "cart_item_id": np.arange(1, n_cart_items+1),
    "cart_id": np.random.choice(carts["cart_id"], n_cart_items),
    "product_id": np.random.choice(products["product_id"], n_cart_items),
    "quantity": np.random.randint(1, 5, n_cart_items)
})

# -----------------------------
# Save to CSV
# -----------------------------
tables = {
    "customers": customers,
    "categories": categories,
    "products": products,
    "addresses": addresses,
    "orders": orders,
    "order_items": order_items,
    "payments": payments,
    "shipping": shipping,
    "reviews": reviews,
    "carts": carts,
    "cart_items": cart_items
}

for name, df in tables.items():
    df.to_csv(f"{name}.csv", index=False)
