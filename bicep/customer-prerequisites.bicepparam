using './customer-prerequisites.bicep'

param location = 'swedencentral'
param resourcePrefix = 'ailab'
param nameSuffix = '01'
param vnetName = 'vnet-ai-lab-01'
param useExistingVnet = false
param agentSubnetName = 'agent-subnet'
param peSubnetName = 'pe-subnet'
param vnetAddressPrefix = '10.77.0.0/23'
param agentSubnetPrefix = '10.77.0.0/24'
param peSubnetPrefix = '10.77.1.0/26'
