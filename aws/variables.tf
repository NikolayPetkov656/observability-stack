variable "region" {
  description = "Where the server runs. eu-central-1 = Frankfurt."
  type        = string
  default     = "eu-central-1"
}

variable "instance_type" {
  description = "Server size. t4g.medium = 2 CPUs, 4 GB memory."
  type        = string
  default     = "t4g.medium"

  validation {
    condition     = startswith(var.instance_type, "t4g.")
    error_message = "Use a t4g size: the system image is for ARM processors."
  }
}

variable "data_disk_gb" {
  description = "Disk for logs, metrics and traces. Can grow later, never shrink."
  type        = number
  default     = 50
}

variable "monthly_budget_usd" {
  description = "AWS emails you when the bill nears this. It does not stop spending."
  type        = number
  default     = 45
}

variable "alert_email" {
  description = "Gets the cost warnings. scripts/tofu.sh takes it from .env."
  type        = string
}
