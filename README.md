# Server-Side DT Shiny App

This Shiny application demonstrates server-side processing for DataTables (DT) with pagination, filtering, and ordering.

## Features

- **Server-side pagination**: Only the current page of data is sent to the client
- **Server-side filtering**: Filtering happens on the server, reducing data transfer
- **Server-side sorting**: Sorting is handled server-side for better performance
- **Native DT controls**: Uses standard DT UI controls for all operations

## Requirements

Install the required R packages:

```r
install.packages(c("shiny", "DT", "DBI", "RSQLite"))
```

**Note**: This example uses SQLite for simplicity. For other databases (PostgreSQL, MySQL, etc.), install the appropriate driver package (e.g., `RPostgres`, `RMySQL`).

## Running the App

### From VS Code

**Option 1: Using the R Extension**
1. Install the [R Extension for VS Code](https://marketplace.visualstudio.com/items?itemName=Ikuyadeu.r) if you haven't already
2. Open `run_app.R` or `app.R` in VS Code
3. Click the "Run" button that appears above the code, or use `Cmd+Enter` (Mac) / `Ctrl+Enter` (Windows/Linux) to run the current line/selection
4. Or right-click in the R file and select "Run Source"

**Option 2: Using VS Code Terminal**
1. Open the integrated terminal in VS Code (`Ctrl+`` ` or `View > Terminal`)
2. Run:
   ```bash
   Rscript run_app.R
   ```
   Or:
   ```bash
   Rscript -e "shiny::runApp('app.R')"
   ```

**Option 3: Interactive R Session**
1. Open the integrated terminal in VS Code
2. Type `R` to start an R session
3. Run:
   ```r
   shiny::runApp("app.R")
   ```

### From RStudio or Command Line

Run the app using:

```r
shiny::runApp("app.R")
```

Or from the command line:

```bash
Rscript run_app.R
```

## Database Setup

Before running the app, you need to set up the database:

1. **Run the setup script** to create the database and populate it with sample data:
   ```r
   source("setup_db.R")
   ```
   Or from the command line:
   ```bash
   Rscript setup_db.R
   ```

2. This will create a SQLite database file (`data.db`) with 10,000 sample rows.

3. **For other databases** (PostgreSQL, MySQL, etc.):
   - Modify `get_db_connection()` in `db_helpers.R` to use your database connection
   - Update `setup_db.R` to use your database-specific SQL syntax
   - Adjust the SQL queries in `db_helpers.R` if needed for your database dialect

## How It Works

The app uses DT's `serverSide = TRUE` option with database-backed processing:

1. **Server-side pagination**: Only the rows for the current page are queried from the database
2. **Server-side filtering**: Filter queries are translated to SQL WHERE clauses
3. **Server-side sorting**: Sort operations are translated to SQL ORDER BY clauses

This makes the app efficient even with very large datasets, as:
- Only the necessary data is queried from the database
- Only the current page is transferred to the browser
- Database indexes can be used for optimal performance

### Architecture

- **`app.R`**: Main Shiny application that handles DT server-side processing
- **`db_helpers.R`**: Database helper functions that build SQL queries from DT parameters
- **`setup_db.R`**: Script to initialize the database with sample data

The app translates DT's search, filter, and order parameters into SQL queries:
- Global search → SQL LIKE conditions across all columns
- Column-specific filters → SQL LIKE conditions for specific columns
- Sorting → SQL ORDER BY clauses
- Pagination → SQL LIMIT and OFFSET clauses

**Important Implementation Note:** When using `dataTableAjax` with server-side processing, DataTables expects data in an **array-of-arrays** format (list of vectors), not an array of objects. The `get_db_page_for_dt()` function converts the data frame to this format before returning it to DT.

## Customizing for Your Database

To use your own database:

1. **Update `get_db_connection()`** in `db_helpers.R`:
   ```r
   get_db_connection <- function() {
     # Example for PostgreSQL
     con <- dbConnect(
       RPostgres::Postgres(),
       host = "localhost",
       port = 5432,
       dbname = "your_db",
       user = "your_user",
       password = "your_password"
     )
     return(con)
   }
   ```

2. **Update `TABLE_NAME` and `COLUMN_NAMES`** in `app.R` to match your table structure

3. **Adjust SQL syntax** in `db_helpers.R` if your database uses different syntax (e.g., PostgreSQL uses `ILIKE` instead of `LIKE` for case-insensitive search)

