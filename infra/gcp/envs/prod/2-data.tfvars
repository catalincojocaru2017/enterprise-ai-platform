# Production starts empty, too. Switch services on through pull requests.
streaming_template = null
cdc                = { enabled = false, stream = false }
airflow            = { enabled = false }
dataform_git       = null
published_products = []
consumers          = {}
llm_url            = ""
