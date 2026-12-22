# Python

Two scripts that run in order: one builds the dataset, one loads it into SQL Server. Both are the versions the project ran on, with a docstring added at the top of each.

| File | What it does |
|---|---|
| `01_generate_synthetic_data.py` | Builds the eleven CSVs with Faker, numpy and random: 10,000 customers, 50 to 100 categories, 5,000 products, 20,000 addresses, 50,000 orders, 200,000 order items, 50,000 payments, 50,000 shipping rows, 30,000 reviews, 5,000 carts and 15,000 cart items. Every generator is seeded at 42, so a run is reproducible. Files land in the current working directory. |
| `02_load_to_sql_server.py` | Reads those CSVs with pandas and appends them to SQL Server in batches, with a batch size per file. Converts every date-like column to `DATE`, and writes progress to `state.json` after each batch, so an interrupted load resumes instead of starting over. |

## Order to run them

1. `pip install pandas numpy faker sqlalchemy pyodbc`, plus the ODBC Driver 17 for SQL Server installed on the machine.
2. `python 01_generate_synthetic_data.py` writes the eleven CSVs into the working directory, `cart.csv` among them.
3. Set `DATA_DIR` and the connection string at the top of `02_load_to_sql_server.py`.
4. `python 02_load_to_sql_server.py` loads them. To load from scratch again, uncomment the `state.json` delete block near the bottom, or delete the file by hand.

Then the warehouse: `sql/02_dwh_schema.sql`, then `sql/03_load_dim_payments.sql`, then the Talend jobs. The whole order is in the main README.

## What the loader handles

- **Delimiters.** The separator is sniffed, not assumed, so it reads both the semicolon-delimited Kaggle exports the project started from and the comma-delimited files the generator writes.
- **Dates.** Every column whose name contains `date` or ends in `_at` is cast to `DATE`. `orders.csv` and `products.csv` are parsed day-first, because the original exports were written that way.
- **Resuming.** `state.json` records how far each file got, so a stopped run continues where it left off instead of reloading from the top.

## Configuration at the top of the loader

- `DATA_DIR = r"C:\downloads\Final_Project_DEPI_dataset"`, the Windows path this was built against.
- The `create_engine` call: `mssql+pyodbc` to `Final_Project_DEPI2` on `localhost` with `trusted_connection=yes`, a Windows login. On another machine, swap in your own driver, server and credentials.
- `STATE_FILE = Path("state.json")`, written next to wherever the script runs.

## Checked end to end

The pair was run in order against a scratch directory: eleven CSVs written, 435,090 rows read and converted, every table matched to a file, every date column coming out as a `date`, and no file left unparsed. The SQL write itself needs a SQL Server instance, which that run did not have.

## Not in this folder

These two scripts generate the data and load it with typed date columns. Any ad-hoc cleaning done in notebooks during the project is not part of this repository; the SQL in `sql/` is what shaped the data into the warehouse afterwards.
