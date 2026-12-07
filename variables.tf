variable "environment" {
  description = "Environment name (e.g., dev, staging, prod)"
  type        = string
  default     = "prod"
}

variable "tags" {
  description = "Tags to apply to all resources"
  type        = map(string)
  default     = {}
}

# CloudFront
variable "cloudfront_distribution" {
  description = "The IDs of the CloudFront distributions to analyze logs for."
  type = object({
    name = optional(string, "global")
    ids  = list(string)
  })
}

# S3 Parquet Logs
variable "s3_parquet_bucket" {
  description = "Configuration for the existing S3 bucket where CloudFront logs in Parquet format are stored"
  type = object({
    name        = string
    logs_prefix = string
  })
}

variable "s3_results_bucket" {
  description = "Configuration for the S3 bucket where analysis results will be stored"
  type = object({
    create                  = bool
    name                    = optional(string)
    output_prefix           = optional(string)
    results_expiration_days = optional(number, 30)
    lifecycle_rules         = optional(list(any), [])
  })

  validation {
    condition     = var.s3_results_bucket.output_prefix != ""
    error_message = "output_prefix must not be empty: an empty prefix would make the athena-results expiration rule cover the whole bucket"
  }

  validation {
    condition     = var.s3_results_bucket.output_prefix == null || endswith(var.s3_results_bucket.output_prefix, "/")
    error_message = "output_prefix must end with \"/\" (e.g. \"athena-results/\")"
  }
}

# Glue Database
variable "glue_database" {
  description = "Name of the Glue database for CloudFront logs"
  type = object({
    name = optional(string)
  })
  default = {
  }
}

# S3 Bucket for Supporters
variable "s3_supporters_files" {
  description = "Configuration for the S3 bucket where supporter data files are stored"
  type = object({
    ip_whitelist_fullpath   = optional(string)
    ip_whitelist_format     = optional(string, "parquet")
    ip_geolocation_fullpath = optional(string)
  })
  default = {
  }
  validation {
    condition     = contains(["parquet", "json", "csv"], var.s3_supporters_files.ip_whitelist_format)
    error_message = "Must be one of: parquet, json, csv"
  }
}

# Grafana
variable "grafana_access" {
  description = "Configuration for Grafana integration. additional_workgroups: extra Athena workgroups the role may query, e.g. while datasources move to the module workgroup."
  type = object({
    create                = bool
    name                  = optional(string, "cloudfront-logs-grafana-access")
    trusted_role_arns     = optional(list(string), [])
    additional_workgroups = optional(list(string), [])
  })
  default = {
    create = false
  }

  validation {
    condition     = !(var.grafana_access.create) || (length(var.grafana_access.trusted_role_arns) > 0)
    error_message = "If grafana_access.create is true, you must provide either trusted_role_arns"
  }
}

# Athena 
## Workgroup
variable "athena_workgroup" {
  description = "Configuration for the Athena workgroup"
  type = object({
    create = bool
    name   = optional(string)
    # ~2.5x the largest query observed on the Grafana dashboards (38 GB)
    bytes_scanned_cutoff_per_query = optional(number, 107374182400)
  })
  default = {
    create = false
    name   = "primary"
  }
}

## Custom Named queries
variable "athena_custom_named_queries" {
  description = "List of custom Athena named queries to create"
  type = list(object({
    name             = string
    description      = optional(string)
    path_to_sql_file = string
  }))
  default = []
}

# Summaries
variable "summaries" {
  description = "Hourly UA summaries (Athena UNLOAD to Parquet) and the Lambda that builds them. alarm_actions: SNS topic ARNs notified when the summarizer fails or stops running. The not-running alarm assumes the default hourly schedule. path_classes: ordered rules, the first match sets cf_ua_hourly.path_class and unmatched requests are `page`; prefixes match the start of cs_uri_stem, patterns are Athena (Java) regular expressions matched anywhere with regexp_like."
  type = object({
    enable   = bool
    schedule = optional(string, "cron(30 * * * ? *)")

    alarm_actions = optional(list(string), [])

    path_classes = optional(list(object({ name = string, prefixes = optional(list(string), []), patterns = optional(list(string), []) })), [])

    robots_agents_url = optional(string, "")
    robots_agents = optional(list(object({
      token    = string
      operator = string
      purpose  = string
      notes    = optional(string, "")
      })), [
      { token = "GPTBot", operator = "OpenAI", purpose = "ai-training" },
      { token = "ClaudeBot", operator = "Anthropic", purpose = "ai-training" },
      { token = "Google-Extended", operator = "Google", purpose = "ai-training", notes = "robots.txt-only token, never sent as UA" },
      { token = "Applebot-Extended", operator = "Apple", purpose = "ai-training", notes = "robots.txt-only token, never sent as UA" },
      { token = "Meta-ExternalAgent", operator = "Meta", purpose = "ai-training" },
      { token = "Googlebot", operator = "Google", purpose = "search" },
      { token = "Bingbot", operator = "Microsoft", purpose = "search" },
      { token = "Applebot", operator = "Apple", purpose = "search" },
      { token = "OAI-SearchBot", operator = "OpenAI", purpose = "ai-search" },
      { token = "PerplexityBot", operator = "Perplexity", purpose = "ai-search" },
      { token = "Claude-SearchBot", operator = "Anthropic", purpose = "ai-search" },
      { token = "Meta-WebIndexer", operator = "Meta", purpose = "ai-search" },
      { token = "ChatGPT-User", operator = "OpenAI", purpose = "ai-user" },
      { token = "Claude-User", operator = "Anthropic", purpose = "ai-user" },
      { token = "Perplexity-User", operator = "Perplexity", purpose = "ai-user" },
      { token = "Meta-ExternalFetcher", operator = "Meta", purpose = "ai-user" },
      { token = "Mediapartners-Google", operator = "Google", purpose = "ads" },
      { token = "GoogleOther", operator = "Google", purpose = "other", notes = "SPUR: training" },
      { token = "CCBot", operator = "Common Crawl", purpose = "ai-training", notes = "SPUR" },
      { token = "Bytespider", operator = "ByteDance", purpose = "ai-training", notes = "SPUR" },
      { token = "Diffbot", operator = "Diffbot", purpose = "ai-training", notes = "SPUR" },
      { token = "cohere-ai", operator = "Cohere", purpose = "ai-training", notes = "SPUR" },
      { token = "FacebookBot", operator = "Meta", purpose = "ai-training", notes = "SPUR" },
      { token = "Amazonbot", operator = "Amazon", purpose = "ai-training", notes = "SPUR" },
      { token = "DeepSeekBot", operator = "DeepSeek", purpose = "ai-training", notes = "SPUR" },
      { token = "AI2Bot", operator = "Allen Institute for AI", purpose = "ai-training", notes = "SPUR" },
      { token = "PanguBot", operator = "Huawei", purpose = "ai-training", notes = "SPUR" },
      { token = "ChatGLM-Spider", operator = "Zhipu AI", purpose = "ai-training", notes = "SPUR" },
      { token = "Timpibot", operator = "Timpi", purpose = "ai-training", notes = "SPUR" },
      { token = "omgili", operator = "Webz.io", purpose = "ai-training", notes = "SPUR" },
      { token = "ImagesiftBot", operator = "ImageSift", purpose = "ai-training", notes = "SPUR" },
      { token = "FirecrawlAgent", operator = "Firecrawl", purpose = "ai-training", notes = "SPUR" },
      { token = "xAI-Bot", operator = "xAI", purpose = "ai-training", notes = "SPUR" },
      { token = "Google-CloudVertexBot", operator = "Google", purpose = "ai-training", notes = "SPUR" },
      { token = "HuggingFace-Bot", operator = "Hugging Face", purpose = "ai-training", notes = "SPUR" },
      { token = "Brightbot", operator = "", purpose = "ai-training", notes = "SPUR" },
      { token = "Webzio-Extended", operator = "Webz.io", purpose = "ai-training", notes = "SPUR" },
      { token = "TerraCotta", operator = "", purpose = "ai-training", notes = "SPUR" },
      { token = "ChatGPT-Browser", operator = "OpenAI", purpose = "ai-user", notes = "SPUR" },
      { token = "MistralAI-User", operator = "Mistral AI", purpose = "ai-user", notes = "SPUR" },
      { token = "Amzn-User", operator = "Amazon", purpose = "ai-user", notes = "SPUR" },
      { token = "Google-Agent", operator = "Google", purpose = "ai-user", notes = "SPUR" },
      { token = "GoogleAgent-Mariner", operator = "Google", purpose = "ai-user", notes = "SPUR" },
      { token = "Gemini-Deep-Research", operator = "Google", purpose = "ai-user", notes = "SPUR" },
      { token = "Google-NotebookLM", operator = "Google", purpose = "ai-user", notes = "SPUR" },
      { token = "DuckAssistBot", operator = "DuckDuckGo", purpose = "ai-user", notes = "SPUR" },
      { token = "PhindBot", operator = "Phind", purpose = "ai-user", notes = "SPUR" },
      { token = "Cohere-Command", operator = "Cohere", purpose = "ai-user", notes = "SPUR" },
      { token = "Devin/", operator = "Cognition", purpose = "ai-user", notes = "SPUR" },
      { token = "YouBot", operator = "You.com", purpose = "ai-search", notes = "SPUR" },
      { token = "PetalBot", operator = "Huawei", purpose = "search", notes = "SPUR: search; Petal Search is a classic engine" },
      { token = "Bravebot", operator = "Brave", purpose = "ai-search", notes = "SPUR" },
      { token = "AzureAI-SearchBot", operator = "Microsoft", purpose = "ai-search", notes = "SPUR" },
      { token = "ExaBot", operator = "Exa", purpose = "ai-search", notes = "SPUR; also matches Exalead Exabot" },
      { token = "Andibot", operator = "Andi", purpose = "ai-search", notes = "SPUR" },
    ])
  })
  default = {
    enable = false
  }

  validation {
    condition = alltrue([
      for a in var.summaries.robots_agents :
      contains(["search", "ai-training", "ai-search", "ai-user", "ads", "other"], a.purpose)
    ])
    error_message = "robots_agents purpose must be one of: search, ai-training, ai-search, ai-user, ads, other"
  }

  validation {
    condition     = length(distinct([for a in var.summaries.robots_agents : lower(a.token)])) == length(var.summaries.robots_agents)
    error_message = "robots_agents tokens must be unique (case-insensitive)"
  }

  validation {
    condition     = var.summaries.robots_agents_url == "" || startswith(var.summaries.robots_agents_url, "https://")
    error_message = "robots_agents_url must be empty or start with https://"
  }

  validation {
    condition     = alltrue([for c in var.summaries.path_classes : can(regex("^[a-z][a-z0-9_-]*$", c.name))])
    error_message = "path_classes names must match ^[a-z][a-z0-9_-]*$"
  }

  validation {
    condition = alltrue([
      for c in var.summaries.path_classes : alltrue([for p in c.prefixes : startswith(p, "/") && !strcontains(p, "'")])
    ])
    error_message = "path_classes prefixes must start with / and not contain '"
  }

  validation {
    condition     = alltrue([for c in var.summaries.path_classes : length(c.prefixes) + length(c.patterns) > 0])
    error_message = "each path_classes rule needs at least one prefix or pattern"
  }

  validation {
    condition = alltrue([
      for c in var.summaries.path_classes : alltrue([for p in c.patterns : !strcontains(p, "'")])
    ])
    error_message = "path_classes patterns must not contain '"
  }
}
