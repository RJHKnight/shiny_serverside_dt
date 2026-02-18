# Database helper functions for DT server-side processing

library(DBI)

# Database connection function
# Modify this based on your database type (SQLite, PostgreSQL, MySQL, etc.)
get_db_connection <- function(db_path = "data.db") {
  # SQLite example - change this for other databases
  con <- dbConnect(RSQLite::SQLite(), db_path)
  return(con)
}

# Example for PostgreSQL (commented out):
# get_db_connection <- function() {
#   con <- dbConnect(
#     RPostgres::Postgres(),
#     host = "localhost",
#     port = 5432,
#     dbname = "your_db",
#     user = "your_user",
#     password = "your_password"
#   )
#   return(con)
# }

# Build WHERE clause from DT search parameters
# - `search_value`: global search string (single box)
# - `column_searches`: list of per-column search strings (from filter='top')
build_where_clause <- function(con, search_value, column_searches, column_names) {
  conditions <- character(0)
  
  # Global search - searches across all columns
  if (!is.null(search_value) && search_value != "") {
    global_conditions <- character(0)
    for (col in column_names) {
      col_id <- as.character(dbQuoteIdentifier(con, col))
      pat <- as.character(dbQuoteString(con, paste0("%", search_value, "%")))
      global_conditions <- c(global_conditions, paste0("CAST(", col_id, " AS TEXT) LIKE ", pat))
    }
    if (length(global_conditions) > 0) {
      conditions <- c(conditions, paste0("(", paste(global_conditions, collapse = " OR "), ")"))
    }
  }
  
  # Column-specific searches
  if (!is.null(column_searches)) {
    for (i in seq_along(column_searches)) {
      search_val <- column_searches[[i]]
      if (!is.null(search_val) && search_val != "") {
        # In DataTables params, `columns` is 0-based; our `column_searches` is already aligned
        # to the displayed columns when rownames = FALSE, so i maps directly to column_names[i].
        col_name <- column_names[i]
        col_id <- as.character(dbQuoteIdentifier(con, col_name))
        pat <- as.character(dbQuoteString(con, paste0("%", search_val, "%")))
        conditions <- c(conditions, paste0("CAST(", col_id, " AS TEXT) LIKE ", pat))
      }
    }
  }
  
  if (length(conditions) > 0) {
    return(paste("WHERE", paste(conditions, collapse = " AND ")))
  }
  return("")
}

# Build ORDER BY clause from DT order parameters
build_order_clause <- function(con, order_list, column_names) {
  if (is.null(order_list) || length(order_list) == 0) {
    return("ORDER BY id ASC")
  }
  
  order_parts <- character(0)
  for (order_item in order_list) {
    # DataTables uses 0-based column indices
    idx0 <- suppressWarnings(as.integer(order_item$column))
    if (is.na(idx0)) next
    idx <- idx0 + 1
    if (idx < 1 || idx > length(column_names)) next

    col_id <- as.character(dbQuoteIdentifier(con, column_names[idx]))
    direction <- toupper(order_item$dir %||% "")
    if (!direction %in% c("ASC", "DESC")) direction <- "ASC"
    order_parts <- c(order_parts, paste(col_id, direction))
  }
  
  if (length(order_parts) > 0) {
    return(paste("ORDER BY", paste(order_parts, collapse = ", ")))
  }
  return("ORDER BY id ASC")
}

# Get total count of rows (for pagination info)
get_total_count <- function(con, table_name, where_clause = "") {
  table_id <- as.character(dbQuoteIdentifier(con, table_name))
  query <- paste("SELECT COUNT(*) as total FROM", table_id, where_clause)
  result <- dbGetQuery(con, query)
  return(result$total)
}

# Simple infix helper (keeps file self-contained; avoids importing rlang)
`%||%` <- function(x, y) if (is.null(x)) y else x

# Translate DataTables params into a DB query and return a DT-compatible payload
#
# params fields typically include:
# - draw, start, length
# - search$value
# - order: list(list(column=<0-based idx>, dir='asc'/'desc'), ...)
# - columns: list(list(search=list(value='...')), ...)
get_db_page_for_dt <- function(con, table_name, column_names, params) {
  start <- params$start %||% 0
  length <- params$length %||% 25
  draw <- params$draw %||% 0
  search_value <- params$search$value %||% NULL

  column_searches <- NULL
  if (!is.null(params$columns)) {
    column_searches <- lapply(params$columns, function(col) col$search$value %||% NULL)
  }

  where_clause <- build_where_clause(con, search_value, column_searches, column_names)
  order_clause <- build_order_clause(con, params$order, column_names)

  table_id <- as.character(dbQuoteIdentifier(con, table_name))
  select_cols <- paste(vapply(column_names, function(nm) as.character(dbQuoteIdentifier(con, nm)), character(1)), collapse = ", ")
  limit_clause <- paste("LIMIT", as.integer(length), "OFFSET", as.integer(start))

  query <- paste(
    "SELECT", select_cols,
    "FROM", table_id,
    where_clause,
    order_clause,
    limit_clause
  )

  # Execute query
  data <- dbGetQuery(con, query)
  
  # CRITICAL: Ensure column order and names match exactly what DT expects
  # Create a new data frame with columns in the exact order specified
  if (nrow(data) > 0) {
    # Reorder columns to match COLUMN_NAMES exactly
    data <- data[, column_names, drop = FALSE]
    # Ensure column names match exactly
    names(data) <- column_names
    
    # Convert Date to character for JSON serialization (DT handles this better as string)
    if ("date" %in% names(data)) {
      data$date <- as.character(as.Date(data$date))
    }
    
    # Keep other columns in their native types - DT can handle these
    # Don't convert everything to character as it causes display issues
  } else {
    # For empty results, create an empty data frame with correct column structure
    # Match the types from the database query
    data <- data.frame(
      id = integer(0),
      name = character(0),
      category = character(0),
      value = numeric(0),
      date = character(0),  # character since we convert dates to strings
      status = character(0),
      stringsAsFactors = FALSE
    )
  }
  
  # Ensure data frame has no row names (DT expects this)
  rownames(data) <- NULL

  # DataTables requires both:
  # - recordsTotal: total rows without filtering
  # - recordsFiltered: total rows after filtering
  records_total <- get_total_count(con, table_name, "")
  records_filtered <- get_total_count(con, table_name, where_clause)

  # Convert data frame to array-of-arrays format for DataTables server-side processing
  # CRITICAL: DataTables expects an array of arrays (not array of objects) when serverSide = true
  # Format: [["1", "Item_1", ...], ["2", "Item_2", ...]] not [{"id": "1", "name": "Item_1"}, ...]
  # This is why we convert to a list of vectors instead of returning the data frame directly
  if (nrow(data) > 0) {
    # Convert all columns to character first
    for (col in names(data)) {
      if (is.factor(data[[col]])) {
        data[[col]] <- as.character(data[[col]])
      } else if (col == "date") {
        # Ensure date is character
        data[[col]] <- as.character(as.Date(data[[col]]))
      } else {
        # Convert everything to character for consistent matrix conversion
        data[[col]] <- as.character(data[[col]])
      }
    }
    # Convert to matrix (array of arrays format)
    data_matrix <- as.matrix(data)
    # Convert back to list of vectors (each row becomes a vector)
    data_list <- lapply(1:nrow(data_matrix), function(i) {
      as.vector(data_matrix[i, ])
    })
  } else {
    data_list <- list()
  }

  list(
    draw = draw,
    recordsTotal = records_total,
    recordsFiltered = records_filtered,
    data = data_list
  )
}

