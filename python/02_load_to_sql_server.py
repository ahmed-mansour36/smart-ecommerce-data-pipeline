"""Load the generated CSVs into SQL Server.

Reads the eleven files listed in FILES, converts every date-like column to a
DATE, and appends each table in batches sized by BATCH_SIZES. Progress is
written to state.json after every batch, so an interrupted run resumes where
it stopped.

Configuration to change before running: DATA_DIR and the create_engine
connection string below are the Windows path and the local SQL Server
instance this was built against.
"""
import pandas as pd
from sqlalchemy import create_engine
import json
from pathlib import Path
from sqlalchemy.types import Date


STATE_FILE = Path("state.json")

DATA_DIR = r"C:\downloads\Final_Project_DEPI_dataset"

BATCH_SIZES = {
    "addresses.csv": 5000,
    "cart.csv": 1000,
    "cart_items.csv":10000,
    "customers.csv": 3000,
    "order_items.csv": 10000,
    "orders.csv": 10000,
    "payments.csv": 10000,
    "reviews.csv": 10000,
    "shipping.csv": 10000,
    "products.csv": 5000,
    "categories.csv": 12
}

FILES = {
    f"{DATA_DIR}\\addresses.csv": "addresses",
    f"{DATA_DIR}\\cart.csv": "cart",
    f"{DATA_DIR}\\cart_items.csv": "cart_items",
    f"{DATA_DIR}\\customers.csv": "customers",
    f"{DATA_DIR}\\order_items.csv": "order_items",
    f"{DATA_DIR}\\orders.csv": "orders",
    f"{DATA_DIR}\\payments.csv": "payments",
    f"{DATA_DIR}\\reviews.csv": "reviews",
    f"{DATA_DIR}\\shipping.csv": "shipping",
    f"{DATA_DIR}\\products.csv": "products",
    f"{DATA_DIR}\\categories.csv": "categories"
}

engine = create_engine(
    "mssql+pyodbc://@localhost/Final_Project_DEPI2?driver=ODBC+Driver+17+for+SQL+Server&trusted_connection=yes"
)

def load_state():
    if STATE_FILE.exists():
        return json.loads(STATE_FILE.read_text(encoding="utf-8"))
    return {}

def save_state(state):
    STATE_FILE.write_text(json.dumps(state, indent=2), encoding="utf-8")

def process_file(path, table_name, batch_size, state):
    # The delimiter is detected, not assumed. The original Kaggle exports are
    # semicolon-delimited and the files this repository generates are
    # comma-delimited, so sep=None lets csv.Sniffer read either one. The python
    # engine is what makes sniffing work; the default C engine ignores sep=None.
    if path.endswith(".json"):
        df = pd.read_json(path)
    else:
        df = pd.read_csv(path, sep=None, engine="python")

    date_cols = [
        col for col in df.columns
        if "date" in col.lower() or col.lower().endswith("_at")
    ]

    for col in date_cols:
        if Path(path).name in ["orders.csv", "products.csv"]:
            df[col] = pd.to_datetime(df[col], errors="coerce", dayfirst=True).dt.date
        else:
            df[col] = pd.to_datetime(df[col], format="%Y-%m-%d", errors="coerce").dt.date

    last_index = state.get(path, 0)
    start = last_index
    end = last_index + batch_size
    batch = df.iloc[start:end]

    if not batch.empty:
        dtype_mapping = {col: Date() for col in date_cols}

        batch.to_sql(
            table_name,
            con=engine,
            if_exists='append',
            index=False,
            dtype=dtype_mapping
        )
        print(f"Inserted {len(batch)} rows into {table_name}")
        if date_cols:
            print(f"Converted to DATE: {', '.join(date_cols)}")

        state[path] = end
        save_state(state)
    else:
        print(f"No more data left in {path}")


# if STATE_FILE.exists():
#     STATE_FILE.unlink()   # ده بيمسح الملف
#     print("🗑️ تم مسح state.json والتحميل هيبدأ من الأول")


state = load_state()

for path, table in FILES.items():
    file_name = Path(path).name
    batch_size = BATCH_SIZES.get(file_name, 100)
    process_file(path, table, batch_size, state)