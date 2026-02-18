# Server-Side DT Shiny App

A Shiny application demonstrating efficient server-side processing for DataTables (DT) with database-backed pagination, filtering, and sorting. This implementation translates DataTables AJAX requests into SQL queries, enabling scalable data visualization for large datasets.

## Overview

This application implements true server-side processing where all data operations (pagination, filtering, sorting) are executed at the database level. Only the current page of results is transferred to the client, making it suitable for datasets of any size.

## Architecture

### Components

- **`app.R`**: Main Shiny application implementing DT server-side processing via `dataTableAjax()`
- **`db_helpers.R`**: Core database query building functions that translate DT parameters to SQL
- **`setup_db.R`**: Database initialization script (SQLite example)

### Data Flow

```
DataTables AJAX Request
    ↓
db_filter() function receives params
    ↓
get_db_page_for_dt() builds SQL query
    ↓
Database executes query (pagination, filtering, sorting)
    ↓
Results converted to array-of-arrays format
    ↓
JSON response sent to DataTables
```

## Technical Implementation

### Server-Side Processing Pattern

The application uses DT's `dataTableAjax()` function with a custom filter function. This pattern allows complete control over how DataTables AJAX requests are processed:

```r
ajax_url <- DT::dataTableAjax(
  session = session,
  data = empty_schema_df,
  outputId = "table",
  filter = db_filter  # Custom function that queries database
)
```

### SQL Query Construction

The `get_db_page_for_dt()` function translates DataTables parameters into SQL:

**Pagination Parameters:**
- `params$start` → SQL `OFFSET`
- `params$length` → SQL `LIMIT`

**Filtering Parameters:**
- `params$search$value` → Global `WHERE` clause with `LIKE` conditions across all columns
- `params$columns[i]$search$value` → Column-specific `WHERE` clauses

**Sorting Parameters:**
- `params$order` → `ORDER BY` clause with column indices mapped to actual column names

**Example SQL Output:**
```sql
SELECT `id`, `name`, `category`, `value`, `date`, `status`
FROM `items`
WHERE (CAST(`id` AS TEXT) LIKE '%search%' OR CAST(`name` AS TEXT) LIKE '%search%')
ORDER BY `id` ASC
LIMIT 25 OFFSET 0
```

### Critical Implementation Detail: Data Format

**DataTables Server-Side Data Format Requirement:**

When using `serverSide: true`, DataTables expects data in an **array-of-arrays** format (row-major), not an array of objects:

```javascript
// ✅ Correct format (array-of-arrays)
{
  "data": [
    ["1", "Item_1", "A", "123.45", "2020-01-01", "Active"],
    ["2", "Item_2", "B", "234.56", "2020-01-02", "Inactive"]
  ]
}

// ❌ Incorrect format (array of objects)
{
  "data": [
    {"id": "1", "name": "Item_1", ...},
    {"id": "2", "name": "Item_2", ...}
  ]
}
```

The `get_db_page_for_dt()` function handles this conversion:

```r
# Convert data frame to list of vectors (array-of-arrays)
data_matrix <- as.matrix(data)
data_list <- lapply(1:nrow(data_matrix), function(i) {
  as.vector(data_matrix[i, ])
})
```

### Database Abstraction

The implementation uses DBI for database abstraction, making it database-agnostic:

- **SQL Injection Prevention**: Uses `dbQuoteIdentifier()` and `dbQuoteString()` for safe SQL construction
- **Database Compatibility**: Works with any DBI-compatible database (SQLite, PostgreSQL, MySQL, etc.)
- **Connection Management**: One connection per Shiny session with proper cleanup

### Response Format

The filter function returns a list matching DataTables server-side processing requirements:

```r
list(
  draw = params$draw,              # Request counter for async handling
  recordsTotal = total_count,      # Total rows without filtering
  recordsFiltered = filtered_count, # Total rows after filtering
  data = data_list                  # Array-of-arrays format
)
```

## Key Functions

### `get_db_page_for_dt(con, table_name, column_names, params)`

Main function that orchestrates the database query:

1. Extracts pagination, filtering, and sorting parameters from DT request
2. Builds WHERE clause from search parameters
3. Builds ORDER BY clause from sort parameters
4. Executes SQL query with LIMIT/OFFSET
5. Converts results to array-of-arrays format
6. Returns DataTables-compatible response

### `build_where_clause(con, search_value, column_searches, column_names)`

Constructs SQL WHERE clause:
- Global search: `(col1 LIKE '%term%' OR col2 LIKE '%term%' OR ...)`
- Column-specific filters: `col1 LIKE '%term%' AND col2 LIKE '%term%'`

### `build_order_clause(con, order_list, column_names)`

Maps DataTables 0-based column indices to actual column names:
- Handles multiple sort columns
- Validates sort direction (ASC/DESC)

## Database Compatibility

### SQLite (Default)

Uses `RSQLite` package. No special configuration needed.

### PostgreSQL

Modify `get_db_connection()`:
```r
get_db_connection <- function() {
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

**Note:** PostgreSQL uses `ILIKE` for case-insensitive search. Update `build_where_clause()` if needed.

### MySQL / MariaDB

Use `RMySQL::MySQL()` driver. Similar connection pattern applies.

## Performance Considerations

- **Indexing**: Ensure database indexes exist on frequently filtered/sorted columns
- **Query Optimization**: The implementation uses parameterized queries with proper SQL escaping
- **Connection Pooling**: Consider connection pooling for production deployments
- **Caching**: For read-heavy workloads, consider caching frequently accessed pages

## Security Considerations

- **SQL Injection**: All user input is properly escaped using DBI quoting functions
- **Connection Security**: Database credentials should be stored securely (environment variables, config files)
- **Input Validation**: Consider adding validation for DT parameters before building SQL queries

## Limitations

- **Complex Filtering**: Current implementation uses `LIKE` for text matching. For advanced filtering (regex, date ranges), extend `build_where_clause()`
- **Join Support**: Single-table queries only. For joins, modify the query building logic
- **Aggregations**: No support for GROUP BY or aggregate functions. Extend `get_db_page_for_dt()` if needed

## Dependencies

- `shiny`: Shiny web application framework
- `DT`: DataTables wrapper for R
- `DBI`: Database interface abstraction
- `RSQLite`: SQLite driver (or equivalent for your database)

## License

[Specify your license here]
