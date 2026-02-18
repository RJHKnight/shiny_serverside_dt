# Script to set up the database and populate with sample data
# Run this once to initialize the database

library(DBI)
library(RSQLite)

# Create database connection
db_path <- "data.db"
con <- dbConnect(RSQLite::SQLite(), db_path)

# Create table
dbExecute(con, "
  CREATE TABLE IF NOT EXISTS items (
    id INTEGER PRIMARY KEY,
    name TEXT NOT NULL,
    category TEXT,
    value REAL,
    date DATE,
    status TEXT
  )
")

# Generate and insert sample data
n <- 10000000  # Generate 10,000 rows for a more realistic example
sample_data <- data.frame(
  id = 1:n,
  name = paste0("Item_", 1:n),
  category = sample(c("A", "B", "C", "D", "E"), n, replace = TRUE),
  value = round(runif(n, 10, 1000), 2),
  date = seq(as.Date("2020-01-01"), by = "day", length.out = n),
  status = sample(c("Active", "Inactive", "Pending"), n, replace = TRUE),
  stringsAsFactors = FALSE
)

# Insert data (clear existing data first)
dbExecute(con, "DELETE FROM items")
dbWriteTable(con, "items", sample_data, append = TRUE, row.names = FALSE)

# Create indexes for better performance
dbExecute(con, "CREATE INDEX IF NOT EXISTS idx_category ON items(category)")
dbExecute(con, "CREATE INDEX IF NOT EXISTS idx_status ON items(status)")
dbExecute(con, "CREATE INDEX IF NOT EXISTS idx_date ON items(date)")

# Verify
count <- dbGetQuery(con, "SELECT COUNT(*) as count FROM items")
cat("Database setup complete!\n")
cat("Total rows:", count$count, "\n")

dbDisconnect(con)

