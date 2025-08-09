output "resource_group" { value = azurerm_resource_group.rg.name }
output "aks_name"       { value = azurerm_kubernetes_cluster.aks.name }
output "aks_oidc_issuer"{ value = azurerm_kubernetes_cluster.aks.oidc_issuer_url }
output "keda_uami_client_id" { value = azurerm_user_assigned_identity.keda_uami.client_id }
output "appinsights_connection_string" { value = azurerm_application_insights.appi.connection_string }
output "cog_endpoint"  { value = azurerm_cognitive_account.cog.endpoint }