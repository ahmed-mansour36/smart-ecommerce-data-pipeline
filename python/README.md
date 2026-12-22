# Python

Two scripts: one builds the dataset, one loads it into SQL Server. Both are the versions the project ran on, with a docstring added at the top of each.

| File | What it does |
|---|---|
| `01_generate_synthetic_data.py` | Builds the eleven CSVs with Faker, numpy and random: 10,000 customers, 50 to 100 categories, 5,000 products, 20,000 addresses, 50,000 orders, 200,000 order items, 50,000 payments, 50,000 shipping rows, 30,000 reviews, 5,000 carts and 15,000 cart items. Every generator is seeded at 42, so a run is reproducible. Files land in the current working directory. |
| `02_load_to_sql_server.py` | Reads those CSVs with pandas and appends them to SQL Server in batches, with a batch size per file. Converts every date-like column to `DATE`, and writes progress to `state.json` after each batch, so an interrupted load resumes instead of starting over. |

## Order to run them

1. `pip install pandas numpy faker sqlalchemy pyodbc`, plus the ODBC Driver 17 for SQL Server installed on the machine.
2. `python 01_generate_synthetic_data.py` to write the CSVs.
3. Rename `carts.csv` to `cart.csv`. The generator writes `carts.csv`; the loader's `FILES` map reads `cart.csv`, because the source table is `cart`. Either rename the file or change that one line.
4. Set `DATA_DIR` and the connection string at the top of `02_load_to_sql_server.py`.
5. `python 02_load_to_sql_server.py`. To load from scratch again, uncomment the `state.json` delete block near the bottom, or delete the file by hand.

Then the warehouse: `sql/02_dwh_schema.sql`, then `sql/03_load_dim_payments.sql`, then the Talend jobs. The whole order is in the main README.

## Two mismatches between the two scripts

Both come from the generator and the loader being written at different points, and neither is fatal once you know about it.

1. **`carts.csv` versus `cart.csv`**, step 3 above.
2. **Delimiters.** The loader reads `orders.csv` and `products.csv` with `sep=";"`, because the original Kaggle exports used semicolons. The generator writes every file with pandas defaults, so it writes those two with commas. Run the pair as they are and those two tables load as a single column. Fix it in either place: write them with `sep=";"` in `01`, or drop them from the semicolon branch in `02` (`if Path(path).name in ["orders.csv", "products.csv"]`).

## What to change before running

- `DATA_DIR = r"C:\downloads\Final_Project_DEPI_dataset"` is the Windows path this was built against.
- The `create_engine` call connects to `Final_Project_DEPI2` on `localhost` with `trusted_connection=yes`, a Windows login. On another machine, swap in your own driver, server and credentials.
- `orders.csv` and `products.csv` are semicolon-delimited in the original dataset, and the loader reads those two with `sep=";"`. The generator writes them comma-delimited, which is the second mismatch above.

## Not in this folder

These two scripts generate the data and load it with typed date columns. Any ad-hoc cleaning done in notebooks during the project is not part of this repository; the SQL in `sql/` is what shaped the data into the warehouse afterwards.
