library(shiny)
library(DT)
library(DBI)

# Source database helper functions
source("db_helpers.R")

# Database configuration
DB_PATH <- "data.db"
TABLE_NAME <- "items"
COLUMN_NAMES <- c("id", "name", "category", "value", "date", "status")

# UI
ui <- fluidPage(
  titlePanel("Server-Side DT Example"),
  
  sidebarLayout(
    sidebarPanel(
      h4("DT Server-Side Processing"),
      p("This example demonstrates server-side pagination, filtering, and ordering."),
      p("All processing happens on the server, making it efficient for large datasets."),
      br(),
      p(strong("Features:")),
      tags$ul(
        tags$li("Server-side pagination"),
        tags$li("Server-side filtering"),
        tags$li("Server-side sorting"),
        tags$li("Native DT controls")
      )
    ),
    
    mainPanel(
      DT::dataTableOutput("table")
    )
  )
)

# Server
server <- function(input, output, session) {

  # One DB connection per Shiny session
  con <- get_db_connection(DB_PATH)
  session$onSessionEnded(function() {
    try(dbDisconnect(con), silent = TRUE)
  })

  # Custom DT filter that translates DataTables AJAX params -> SQL -> result payload
  db_filter <- function(data, params) {
    tryCatch({
      result <- get_db_page_for_dt(
        con = con,
        table_name = TABLE_NAME,
        column_names = COLUMN_NAMES,
        params = params
      )
      result
    }, error = function(e) {
      message("DT ajax error: ", conditionMessage(e))
      # Return empty list (array format) to match what we return normally
      list(
        draw = if (!is.null(params$draw)) params$draw else 0,
        recordsTotal = 0,
        recordsFiltered = 0,
        data = list()
      )
    })
  }

  output$table <- DT::renderDT({
    # An empty "schema" data frame so DT knows the columns; actual rows come from AJAX
    # Match the structure that will be returned (dates as character, others as their types)
    empty <- data.frame(
      id = integer(0),
      name = character(0),
      category = character(0),
      value = numeric(0),
      date = character(0),  # character since we convert dates to strings
      status = character(0),
      stringsAsFactors = FALSE
    )

    ajax_url <- DT::dataTableAjax(
      session = session,
      # data can be anything; it's passed as the first arg to `db_filter` (we ignore it)
      data = empty,
      outputId = "table",
      filter = db_filter
    )

    DT::datatable(
      empty,
      options = list(
        processing = TRUE,
        serverSide = TRUE,
        # Canonical wiring for DataTables AJAX in DT
        ajax = list(url = ajax_url, type = "POST"),
        pageLength = 25,
        lengthMenu = c(10, 25, 50, 100),
        order = list(list(0, "asc")),
        scrollX = TRUE,
        scrollY = "500px",
        language = list(
          search = "Filter:",
          lengthMenu = "Show _MENU_ entries",
          info = "Showing _START_ to _END_ of _TOTAL_ entries",
          paginate = list(
            first = "First",
            last = "Last",
            `next` = "Next",
            previous = "Previous"
          )
        )
      ),
      filter = "top",  # Enable column filters
      rownames = FALSE,
      selection = "none"
    )
  })
}

# Run the application
shinyApp(ui = ui, server = server)

