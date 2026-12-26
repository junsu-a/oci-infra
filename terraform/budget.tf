resource "oci_budget_budget" "monthly_guardrail" {
  count = var.budget_alert_email != "" ? 1 : 0

  compartment_id = var.tenancy_ocid
  amount         = var.monthly_budget_amount
  reset_period   = "MONTHLY"
  target_type    = "COMPARTMENT"
  targets        = [var.tenancy_ocid]
  display_name   = "${var.project_name}-monthly-budget"
  description    = "Monthly tenancy-wide spend guardrail (USD ${var.monthly_budget_amount}/month) for PAYG Always Free workloads."
  freeform_tags  = local.common_tags
}

resource "oci_budget_alert_rule" "actual_spend" {
  count = var.budget_alert_email != "" ? 1 : 0

  budget_id      = oci_budget_budget.monthly_guardrail[0].id
  display_name   = "${var.project_name}-actual-100pct"
  type           = "ACTUAL"
  threshold      = 100
  threshold_type = "PERCENTAGE"
  recipients     = var.budget_alert_email
  description    = "Alerts when actual monthly tenancy spend reaches 100% of the budget."
  message        = "WARNING: OCI actual monthly spend has reached or exceeded USD ${var.monthly_budget_amount}."
}

resource "oci_budget_alert_rule" "forecast_spend" {
  count = var.budget_alert_email != "" ? 1 : 0

  budget_id      = oci_budget_budget.monthly_guardrail[0].id
  display_name   = "${var.project_name}-forecast-100pct"
  type           = "FORECAST"
  threshold      = 100
  threshold_type = "PERCENTAGE"
  recipients     = var.budget_alert_email
  description    = "Alerts proactively when forecasted monthly tenancy spend reaches 100% of the budget."
  message        = "EARLY WARNING: OCI forecasted monthly spend is projected to reach or exceed USD ${var.monthly_budget_amount}."
}
