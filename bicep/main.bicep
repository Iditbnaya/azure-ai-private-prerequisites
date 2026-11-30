// Adapted from microsoft-foundry/foundry-samples Template 15.
targetScope = 'resourceGroup'
import { checkedResourceName, checkedResourceId } from 'modules-network-secured/deployment-functions.bicep'

@description('Select the same region as Stage 1. Confirm regional SKU, model and quota availability before deployment.')
@allowed([
  'australiaeast'
  'brazilsouth'
  'canadaeast'
  'eastus'
  'eastus2'
  'francecentral'
  'germanywestcentral'
  'italynorth'
  'japaneast'
  'koreacentral'
  'norwayeast'
  'polandcentral'
  'southafricanorth'
  'southcentralus'
  'southindia'
  'spaincentral'
  'swedencentral'
  'switzerlandnorth'
  'uaenorth'
  'uksouth'
  'westeurope'
  'westus'
  'westus3'
])
param location string
@description('Workload tag only; does not change resource names.')
@minLength(1)
@maxLength(6)
param workload string = 'ai'
@allowed(['dev', 'test', 'prod'])
param env string = 'prod'
@description('Additional policy tags. Workload, environment and region tags are enforced by the template.')
param tags object = {}
var resourceTags = union(tags, { workload: workload, environment: env, region: location })
@description('Exact name for the Azure AI Foundry account resource, not your personal Azure account. Also used for its custom subdomain; choose a globally unique name and retain it on reruns.')
@minLength(2)
@maxLength(64)
param accountName string
@description('Exact name for the project inside the Azure AI Foundry account. Keep the same name when redeploying.')
@minLength(1)
param projectName string

// Model deployment parameters
@description('Exact name for your model deployment. This is separate from the catalog Model Name below.')
@minLength(1)
param modelDeploymentName string
@description('The name of the model you want to deploy')
param modelName string = 'gpt-4.1'
@description('The provider of your model')
param modelFormat string = 'OpenAI'
@description('The version of your model')
param modelVersion string = '2025-04-14'
@description('The sku of your model deployment')
param modelSkuName string = 'GlobalStandard'
@description('The tokens per minute (TPM) of your model deployment')
@minValue(1)
param modelCapacity int = 30

var uniqueSuffix = uniqueString(resourceGroup().id, deployment().name)
var resolvedAccountName = checkedResourceName(accountName, 'accountName')
var resolvedProjectName = checkedResourceName(projectName, 'projectName')

@description('This project will be a sub-resource of your account')
param projectDescription string = 'A project for the AI Foundry account with network secured deployed Agent'

@description('The display name of the project')
param displayName string = 'network secured agent project'

// Virtual Network parameters
@description('Exact VNet name, required for creation. Leave blank when reusing Stage 1 through existingVnetResourceId.')
param vnetName string = ''

@description('The name of Agents Subnet')
@minLength(1)
param agentSubnetName string = 'agent-subnet'

@description('The name of Private Endpoint subnet')
@minLength(1)
param peSubnetName string = 'pe-subnet'

// Existing resources
@description('Existing Virtual Network Resource ID')
param existingVnetResourceId string = ''

@description('Reviewed VNet address space, validated against the existing VNet when reusing one.')
param vnetAddressPrefix string = '10.77.0.0/23'

@description('Address prefix for the agent subnet')
param agentSubnetPrefix string = '10.77.0.0/24'

@description('Address prefix for the private endpoint subnet')
param peSubnetPrefix string = '10.77.1.0/26'

@description('The AI Search Service full ARM Resource ID (optional)')
param aiSearchResourceId string = ''
@description('The AI Storage Account full ARM Resource ID (optional)')
param azureStorageAccountResourceId string = ''
@description('The Cosmos DB Account full ARM Resource ID (optional)')
param azureCosmosDBAccountResourceId string = ''

@description('Subscription for all private DNS zones, new or reused. Empty uses the deployment subscription.')
param dnsZonesSubscriptionId string = ''
param dnsZoneResourceGroupName string = resourceGroup().name
param existingDnsZoneResourceIds object = {}
@description('Exact VNet link name to use in each private DNS zone. Match Stage 1 and retain it on reruns.')
@minLength(1)
param dnsZoneLinkName string
@description('Optional per-zone link names, keyed by zone FQDN. Takes precedence over dnsZoneLinkName for the specified zones.')
param dnsZoneLinkNames object = {}

@description('Object mapping DNS zone names to their resource group')
param existingDnsZones object = {
  'privatelink.services.ai.azure.com': ''
  'privatelink.openai.azure.com': ''
  'privatelink.cognitiveservices.azure.com': ''
  'privatelink.search.windows.net': ''
  'privatelink.blob.${environment().suffixes.storage}': ''
  'privatelink.documents.azure.com': ''
}

@description('Zone Names for Validation of existing Private Dns Zones')
param dnsZoneNames array = [
  'privatelink.services.ai.azure.com'
  'privatelink.openai.azure.com'
  'privatelink.cognitiveservices.azure.com'
  'privatelink.search.windows.net'
  'privatelink.blob.${environment().suffixes.storage}'
  'privatelink.documents.azure.com'
]

@description('Existing firewall private IP. Empty creates no UDR; both subnets remain private.')
param firewallPrivateIp string = ''
@description('Exact route table name, required only when firewallPrivateIp is supplied. Match Stage 1 and retain it on reruns.')
param routeTableName string = ''

@description('Exact name for the Foundry account private endpoint.')
@minLength(1)
param aiAccountPrivateEndpointName string
@description('Exact name for the Search private endpoint.')
@minLength(1)
param aiSearchPrivateEndpointName string
@description('Exact name for the storage Blob private endpoint.')
@minLength(1)
param storagePrivateEndpointName string
@description('Exact name for the Cosmos DB private endpoint.')
@minLength(1)
param cosmosDBPrivateEndpointName string

@description('Search replicas. Three supports query and indexing availability; validate regional capacity and SKU limits.')
@minValue(1)
@maxValue(12)
param searchReplicaCount int = 3

@allowed([1, 2, 3, 4, 6, 12])
param searchPartitionCount int = 1

@allowed(['basic', 'standard', 'standard2', 'standard3', 'storage_optimized_l1', 'storage_optimized_l2'])
param searchSkuName string = 'standard'
param searchDisableLocalAuth bool = true
@allowed(['disabled', 'free', 'standard'])
param searchSemanticSearch string = 'disabled'

@description('Storage redundancy SKU. Verify regional support; geo-replication alone is not an application DR plan.')
@allowed(['Standard_LRS', 'Standard_ZRS', 'Standard_GRS', 'Standard_RAGRS', 'Standard_GZRS', 'Standard_RAGZRS'])
param storageSkuName string = 'Standard_ZRS'
param storageAllowSharedKeyAccess bool = false
@allowed([
  'None'
  'AzureServices'
  'Logging'
  'Metrics'
  'Logging, Metrics'
  'AzureServices, Logging'
  'AzureServices, Metrics'
  'AzureServices, Logging, Metrics'
])
param storageNetworkAclBypass string = 'None'

@description('Enable Cosmos DB availability-zone redundancy only in a supported region. This template remains single-region.')
param cosmosZoneRedundant bool = false
param cosmosDisableLocalAuth bool = true
@minValue(60)
@maxValue(1440)
param cosmosBackupIntervalInMinutes int = 240
@minValue(8)
@maxValue(720)
param cosmosBackupRetentionInHours int = 24
@allowed(['Geo', 'Local', 'Zone'])
param cosmosBackupStorageRedundancy string = 'Geo'

@description('Exact, globally unique Cosmos DB account name (3-44 lowercase letters, digits or hyphens). Required for creation; ignored when azureCosmosDBAccountResourceId is supplied.')
param cosmosDBName string = ''
@description('Exact, globally unique Search service name (2-60 lowercase letters, digits or hyphens). Required for creation; ignored when aiSearchResourceId is supplied.')
param aiSearchName string = ''
@description('Exact, globally unique storage account name (3-24 lowercase letters or digits). Required for creation; ignored when azureStorageAccountResourceId is supplied.')
param azureStorageName string = ''

// Check if existing resources have been passed in
var storagePassedIn = azureStorageAccountResourceId != ''
var searchPassedIn = aiSearchResourceId != ''
var cosmosPassedIn = azureCosmosDBAccountResourceId != ''
var existingVnetPassedIn = existingVnetResourceId != ''

var acsParts = split(checkedResourceId(aiSearchResourceId, 'Microsoft.Search/searchServices'), '/')
var aiSearchServiceSubscriptionId = searchPassedIn ? acsParts[2] : subscription().subscriptionId
var aiSearchServiceResourceGroupName = searchPassedIn ? acsParts[4] : resourceGroup().name

var cosmosParts = split(checkedResourceId(azureCosmosDBAccountResourceId, 'Microsoft.DocumentDB/databaseAccounts'), '/')
var cosmosDBSubscriptionId = cosmosPassedIn ? cosmosParts[2] : subscription().subscriptionId
var cosmosDBResourceGroupName = cosmosPassedIn ? cosmosParts[4] : resourceGroup().name

var storageParts = split(checkedResourceId(azureStorageAccountResourceId, 'Microsoft.Storage/storageAccounts'), '/')
var azureStorageSubscriptionId = storagePassedIn ? storageParts[2] : subscription().subscriptionId
var azureStorageResourceGroupName = storagePassedIn ? storageParts[4] : resourceGroup().name

var vnetParts = split(checkedResourceId(existingVnetResourceId, 'Microsoft.Network/virtualNetworks'), '/')
var vnetSubscriptionId = existingVnetPassedIn ? vnetParts[2] : subscription().subscriptionId
var vnetResourceGroupName = existingVnetPassedIn ? vnetParts[4] : resourceGroup().name
var resolvedVnetName = existingVnetPassedIn ? last(vnetParts) : checkedResourceName(vnetName, 'vnetName')

// Resolve DNS zones subscription ID
var resolvedDnsZonesSubscriptionId = empty(dnsZonesSubscriptionId)
  ? subscription().subscriptionId
  : dnsZonesSubscriptionId

@description('The name of the project capability host to be created')
@minLength(1)
param projectCapHost string

// Create Virtual Network and Subnets
module vnet 'modules-network-secured/network-agent-vnet.bicep' = {
  name: 'vnet-${uniqueSuffix}-deployment'
  params: {
    location: location
    vnetName: resolvedVnetName
    useExistingVnet: existingVnetPassedIn
    existingVnetResourceGroupName: vnetResourceGroupName
    agentSubnetName: agentSubnetName
    peSubnetName: peSubnetName
    vnetAddressPrefix: vnetAddressPrefix
    agentSubnetPrefix: agentSubnetPrefix
    peSubnetPrefix: peSubnetPrefix
    existingVnetSubscriptionId: vnetSubscriptionId
    firewallPrivateIp: firewallPrivateIp
    routeTableName: routeTableName
    tags: resourceTags
  }
}

/*
  Create the AI Services account and model deployment
*/
module aiAccount 'modules-network-secured/ai-account-identity.bicep' = {
  name: 'account-${uniqueSuffix}-deployment'
  params: {
    accountName: resolvedAccountName
    location: location
    modelDeploymentName: checkedResourceName(modelDeploymentName, 'modelDeploymentName')
    modelName: modelName
    modelFormat: modelFormat
    modelVersion: modelVersion
    modelSkuName: modelSkuName
    modelCapacity: modelCapacity
    agentSubnetId: vnet.outputs.agentSubnetId
    tags: resourceTags
  }
}

/*
  Validate existing resources
*/
module validateExistingResources 'modules-network-secured/validate-existing-resources.bicep' = {
  name: 'validate-existing-resources-${uniqueSuffix}-deployment'
  params: {
    aiSearchResourceId: aiSearchResourceId
    azureStorageAccountResourceId: azureStorageAccountResourceId
    azureCosmosDBAccountResourceId: azureCosmosDBAccountResourceId
  }
}

// Create new agent dependent resources
module aiDependencies 'modules-network-secured/standard-dependent-resources.bicep' = {
  name: 'dependencies-${uniqueSuffix}-deployment'
  params: {
    location: location
    azureStorageName: azureStorageName
    aiSearchName: aiSearchName
    cosmosDBName: cosmosDBName
    aiSearchResourceId: aiSearchResourceId
    aiSearchExists: searchPassedIn
    azureStorageAccountResourceId: azureStorageAccountResourceId
    azureStorageExists: storagePassedIn
    cosmosDBResourceId: azureCosmosDBAccountResourceId
    cosmosDBExists: cosmosPassedIn
    privateDefaults: true
    searchReplicaCount: searchReplicaCount
    searchPartitionCount: searchPartitionCount
    searchSkuName: searchSkuName
    searchDisableLocalAuth: searchDisableLocalAuth
    searchSemanticSearch: searchSemanticSearch
    sku: { name: storageSkuName }
    cosmosZoneRedundant: cosmosZoneRedundant
    storageAllowSharedKeyAccess: storageAllowSharedKeyAccess
    storageNetworkAclBypass: storageNetworkAclBypass
    cosmosDisableLocalAuth: cosmosDisableLocalAuth
    cosmosBackupIntervalInMinutes: cosmosBackupIntervalInMinutes
    cosmosBackupRetentionInHours: cosmosBackupRetentionInHours
    cosmosBackupStorageRedundancy: cosmosBackupStorageRedundancy
    tags: resourceTags
  }
  dependsOn: [validateExistingResources]
}

resource storage 'Microsoft.Storage/storageAccounts@2022-05-01' existing = {
  name: aiDependencies.outputs.azureStorageName
  scope: resourceGroup(azureStorageSubscriptionId, azureStorageResourceGroupName)
}

resource aiSearch 'Microsoft.Search/searchServices@2023-11-01' existing = {
  name: aiDependencies.outputs.aiSearchName
  scope: resourceGroup(
    aiDependencies.outputs.aiSearchServiceSubscriptionId,
    aiDependencies.outputs.aiSearchServiceResourceGroupName
  )
}

resource cosmosDB 'Microsoft.DocumentDB/databaseAccounts@2024-11-15' existing = {
  name: aiDependencies.outputs.cosmosDBName
  scope: resourceGroup(cosmosDBSubscriptionId, cosmosDBResourceGroupName)
}

// Private Endpoint and DNS Configuration
module privateEndpointAndDNS 'modules-network-secured/private-endpoint-and-dns.bicep' = {
  name: '${uniqueSuffix}-private-endpoint'
  params: {
    location: location
    aiAccountName: aiAccount.outputs.accountName
    aiSearchName: aiDependencies.outputs.aiSearchName
    storageName: aiDependencies.outputs.azureStorageName
    cosmosDBName: aiDependencies.outputs.cosmosDBName
    vnetName: vnet.outputs.virtualNetworkName
    peSubnetName: vnet.outputs.peSubnetName
    vnetResourceGroupName: vnet.outputs.virtualNetworkResourceGroup
    vnetSubscriptionId: vnet.outputs.virtualNetworkSubscriptionId
    cosmosDBSubscriptionId: cosmosDBSubscriptionId
    cosmosDBResourceGroupName: cosmosDBResourceGroupName
    aiSearchSubscriptionId: aiSearchServiceSubscriptionId
    aiSearchResourceGroupName: aiSearchServiceResourceGroupName
    storageAccountResourceGroupName: azureStorageResourceGroupName
    storageAccountSubscriptionId: azureStorageSubscriptionId
    existingDnsZones: existingDnsZones
    dnsZonesSubscriptionId: resolvedDnsZonesSubscriptionId
    dnsZoneResourceGroupName: dnsZoneResourceGroupName
    existingDnsZoneResourceIds: existingDnsZoneResourceIds
    dnsZoneLinkName: dnsZoneLinkName
    dnsZoneLinkNames: dnsZoneLinkNames
    dnsZoneNames: dnsZoneNames
    aiAccountPrivateEndpointName: checkedResourceName(aiAccountPrivateEndpointName, 'aiAccountPrivateEndpointName')
    aiSearchPrivateEndpointName: checkedResourceName(aiSearchPrivateEndpointName, 'aiSearchPrivateEndpointName')
    storagePrivateEndpointName: checkedResourceName(storagePrivateEndpointName, 'storagePrivateEndpointName')
    cosmosDBPrivateEndpointName: checkedResourceName(cosmosDBPrivateEndpointName, 'cosmosDBPrivateEndpointName')
    tags: resourceTags
  }
  dependsOn: [
    aiSearch
    storage
    cosmosDB
  ]
}

/*
  Creates a new project (sub-resource of the AI Services account)
*/
module aiProject 'modules-network-secured/ai-project-identity.bicep' = {
  name: 'project-${uniqueSuffix}-deployment'
  params: {
    projectName: resolvedProjectName
    projectDescription: projectDescription
    displayName: displayName
    location: location
    aiSearchName: aiDependencies.outputs.aiSearchName
    aiSearchServiceResourceGroupName: aiDependencies.outputs.aiSearchServiceResourceGroupName
    aiSearchServiceSubscriptionId: aiDependencies.outputs.aiSearchServiceSubscriptionId
    cosmosDBName: aiDependencies.outputs.cosmosDBName
    cosmosDBSubscriptionId: aiDependencies.outputs.cosmosDBSubscriptionId
    cosmosDBResourceGroupName: aiDependencies.outputs.cosmosDBResourceGroupName
    azureStorageName: aiDependencies.outputs.azureStorageName
    azureStorageSubscriptionId: aiDependencies.outputs.azureStorageSubscriptionId
    azureStorageResourceGroupName: aiDependencies.outputs.azureStorageResourceGroupName
    accountName: aiAccount.outputs.accountName
    tags: resourceTags
  }
  dependsOn: [
    privateEndpointAndDNS
    cosmosDB
    aiSearch
    storage
  ]
}

module formatProjectWorkspaceId 'modules-network-secured/format-project-workspace-id.bicep' = {
  name: 'format-project-workspace-id-${uniqueSuffix}-deployment'
  params: {
    projectWorkspaceId: aiProject.outputs.projectWorkspaceId
  }
}

/*
  Assigns the project SMI the storage blob data contributor role
*/
module storageAccountRoleAssignment 'modules-network-secured/azure-storage-account-role-assignment.bicep' = {
  name: 'storage-${uniqueSuffix}-deployment'
  scope: resourceGroup(azureStorageSubscriptionId, azureStorageResourceGroupName)
  params: {
    azureStorageName: aiDependencies.outputs.azureStorageName
    projectPrincipalId: aiProject.outputs.projectPrincipalId
  }
  dependsOn: [
    storage
    privateEndpointAndDNS
  ]
}

// The Cosmos DB Operator role must be assigned before the caphost is created
module cosmosAccountRoleAssignments 'modules-network-secured/cosmosdb-account-role-assignment.bicep' = {
  name: 'cosmos-account-ra-${uniqueSuffix}-deployment'
  scope: resourceGroup(cosmosDBSubscriptionId, cosmosDBResourceGroupName)
  params: {
    cosmosDBName: aiDependencies.outputs.cosmosDBName
    projectPrincipalId: aiProject.outputs.projectPrincipalId
  }
  dependsOn: [
    cosmosDB
    privateEndpointAndDNS
  ]
}

// AI Search role assignments
module aiSearchRoleAssignments 'modules-network-secured/ai-search-role-assignments.bicep' = {
  name: 'ai-search-ra-${uniqueSuffix}-deployment'
  scope: resourceGroup(aiSearchServiceSubscriptionId, aiSearchServiceResourceGroupName)
  params: {
    aiSearchName: aiDependencies.outputs.aiSearchName
    projectPrincipalId: aiProject.outputs.projectPrincipalId
  }
  dependsOn: [
    aiSearch
    privateEndpointAndDNS
  ]
}

// Capability host for the project
module addProjectCapabilityHost 'modules-network-secured/add-project-capability-host.bicep' = {
  name: 'capabilityHost-configuration-${uniqueSuffix}-deployment'
  params: {
    accountName: aiAccount.outputs.accountName
    projectName: aiProject.outputs.projectName
    cosmosDBConnection: aiProject.outputs.cosmosDBConnection
    azureStorageConnection: aiProject.outputs.azureStorageConnection
    aiSearchConnection: aiProject.outputs.aiSearchConnection
    projectCapHost: checkedResourceName(projectCapHost, 'projectCapHost')
  }
  dependsOn: [
    aiSearch
    storage
    cosmosDB
    privateEndpointAndDNS
    cosmosAccountRoleAssignments
    storageAccountRoleAssignment
    aiSearchRoleAssignments
  ]
}

// Storage Blob Data Owner role (must be assigned after caphost)
module storageContainersRoleAssignment 'modules-network-secured/blob-storage-container-role-assignments.bicep' = {
  name: 'storage-containers-ra-${uniqueSuffix}-deployment'
  scope: resourceGroup(azureStorageSubscriptionId, azureStorageResourceGroupName)
  params: {
    aiProjectPrincipalId: aiProject.outputs.projectPrincipalId
    storageName: aiDependencies.outputs.azureStorageName
    workspaceId: formatProjectWorkspaceId.outputs.projectWorkspaceIdGuid
  }
  dependsOn: [
    addProjectCapabilityHost
  ]
}

// Cosmos Built-In Data Contributor role (must be assigned after caphost)
module cosmosContainerRoleAssignments 'modules-network-secured/cosmos-container-role-assignments.bicep' = {
  name: 'cosmos-containers-ra-${uniqueSuffix}-deployment'
  scope: resourceGroup(cosmosDBSubscriptionId, cosmosDBResourceGroupName)
  params: {
    cosmosAccountName: aiDependencies.outputs.cosmosDBName
    projectWorkspaceId: formatProjectWorkspaceId.outputs.projectWorkspaceIdGuid
    projectPrincipalId: aiProject.outputs.projectPrincipalId
  }

  dependsOn: [
    addProjectCapabilityHost
    storageContainersRoleAssignment
  ]
}

output existingVnetResourceId string = vnet.outputs.virtualNetworkId
output vnetAddressPrefix string = vnet.outputs.vnetAddressPrefix
output agentSubnetPrefix string = vnet.outputs.agentSubnetPrefix
output peSubnetPrefix string = vnet.outputs.peSubnetPrefix
output aiSearchResourceId string = aiDependencies.outputs.aiSearchID
output azureStorageAccountResourceId string = aiDependencies.outputs.azureStorageId
output azureCosmosDBAccountResourceId string = aiDependencies.outputs.cosmosDBId
output dnsZonesSubscriptionId string = resolvedDnsZonesSubscriptionId
