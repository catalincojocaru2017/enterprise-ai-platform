# Expensive switches. All off is the resting state of the lab.
streaming_template = null                                # lab 9:  "gs://<project>-work/templates/ticket-events-<version>.json"
cdc                = { enabled = false, stream = false } # lab 10
airflow            = { enabled = false }                 # lab 12
dataform_git       = null                                # lab 11: { url = "https://github.com/catalincojocaru2017/enterprise-ai-platform-sql.git" }
published_products = []                                  # lab 13: ["support-insights"]
consumers          = {}                                  # lab 13: { support-insights = { analyst = "group:analysts@example.com" } }
llm_url            = ""                                  # lab 28
