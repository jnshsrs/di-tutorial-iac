variable "location" { default = "westeurope" }
variable "prefix"   { default = "di-dev-weu" }
variable "tags" {
  type    = map(string)
  default = { project = "di", env = "dev" }
}