# Azure AI private infrastructure prerequisites

[![Deploy prerequisites to Azure](https://raw.githubusercontent.com/Azure/azure-quickstart-templates/master/1-CONTRIBUTION-GUIDE/images/deploytoazure.svg?sanitize=true)](https://portal.azure.com/#create/Microsoft.Template/uri/https%3A%2F%2Fraw.githubusercontent.com%2FIditbnaya%2Fazure-ai-private-prerequisites%2Frefs%2Fheads%2Fmain%2Fbicep%2Fcustomer-prerequisites.json)

Deploy the VNet and BYO data services needed before a private Foundry deployment.
**This template does not create agent/PE subnets or private endpoints: the later
Foundry template creates them. It does not deploy Foundry itself.**
No subscription IDs, customer resource IDs or credentials are embedded.

## What it deploys

| Resource | Configuration |
|---|---|
| VNet | `10.77.0.0/23` by default, with no subnets; optionally reuse an existing VNet without modification |
| Azure AI Search | Standard, one replica and partition, managed identity |
| Storage | StorageV2, Standard_ZRS, HTTPS/TLS1.2 only, no public blobs |
| Cosmos DB | NoSQL account, Session consistency, one region |
| Private DNS | Three zones with VNet links and autoregistration disabled |

Private DNS zones: `privatelink.search.windows.net`,
`privatelink.blob.core.windows.net`, `privatelink.documents.azure.com`.
Public network access and local/key authentication are disabled on all data
services. No secrets are generated or printed.

The data services intentionally remain inaccessible until the later Foundry
deployment creates the PE subnet, private endpoints and DNS zone groups.
This template does not create subnet resources, private endpoints, Foundry
accounts/projects/models, databases/containers, indexes, a firewall, route table,
NAT gateway, peering, client VM or RBAC assignments. Search Standard and Storage
incur Azure charges.

## Before deploying

1. Select a subscription with permission to deploy into the chosen resource group.
2. Register `Microsoft.Network`, `Microsoft.Storage`, `Microsoft.Search` and
   `Microsoft.DocumentDB` if needed. Register `Microsoft.App` before the later
   Foundry deployment. Provider registration is a subscription-level prerequisite;
   this template creates only resource-group resources.
3. Use Sweden Central, the currently supported region.
4. For a new VNet, leave `useExistingVnet = false`. For an existing VNet, set
   `useExistingVnet = true` and its exact `vnetName`. The existing VNet must be in
   the selected resource group and contain the planned subnet address ranges.
   After Foundry creates subnets, use `useExistingVnet = true` for prerequisite
   reruns so the VNet and its subnets are not rewritten.
5. Choose two disjoint subnet ranges contained in the VNet. These parameters are
   handoff values only; no subnets are created here.

The default data names use a deterministic resource-group hash plus `nameSuffix`.
For a global name collision, change `nameSuffix` from `01` to `02`, then `03`, etc.,
or supply explicit unique names. Retain the final suffix/names for every rerun.
The portal template does not automatically check or retry global names.
Custom `resourcePrefix` must contain lowercase letters/digits and be at most
seven characters; `nameSuffix` should be two digits.

## Portal deployment

Click **Deploy prerequisites to Azure**, select your subscription/resource group,
review names and CIDRs, and deploy. The compiled JSON embeds the data-service
module; the portal does not need to download private Bicep source.

Outputs include all eight prerequisite values plus `agentSubnetName`,
`peSubnetName` and a non-secret `foundryParameters` handoff object:

```text
existingVnetResourceId
vnetAddressPrefix
agentSubnetPrefix
peSubnetPrefix
aiSearchResourceId
azureStorageAccountResourceId
azureCosmosDBAccountResourceId
dnsZonesSubscriptionId
```

## CLI deployment

Clone this public repository and edit `bicep/customer-prerequisites.bicepparam`.
The example assumes the resource group already exists. Replace the example
subscription and resource-group values:

```powershell
$subscription = '<your-subscription-id>'
$resourceGroup = '<your-resource-group>'
az bicep lint --file .\bicep\customer-prerequisites.bicep
az bicep build --file .\bicep\customer-prerequisites.bicep
az deployment group validate --subscription $subscription --resource-group $resourceGroup --template-file .\bicep\customer-prerequisites.bicep --parameters .\bicep\customer-prerequisites.bicepparam
az deployment group what-if --subscription $subscription --resource-group $resourceGroup --template-file .\bicep\customer-prerequisites.bicep --parameters .\bicep\customer-prerequisites.bicepparam
az deployment group create --subscription $subscription --resource-group $resourceGroup --name private-ai-prerequisites --mode Incremental --template-file .\bicep\customer-prerequisites.bicep --parameters .\bicep\customer-prerequisites.bicepparam
az deployment group show --subscription $subscription --resource-group $resourceGroup --name private-ai-prerequisites --query properties.outputs -o json
```

Review what-if before deploying. Azure may report default/read-only fields as
modifications; distinguish those from real changes. Do not use Complete mode.

## Stage 2: the Foundry template creates the subnets and private endpoints

Use the prerequisite resource IDs, subnet names/prefixes and DNS resource-group
mapping from `foundryParameters` in the separately reviewed Foundry deployment.
It is a values object, not an ARM parameters file.

For a fresh VNet, the default handoff matches the Foundry template's default names:

```text
agentSubnetName = agent-subnet
peSubnetName = pe-subnet
agentSubnetPrefix = 10.77.0.0/24
peSubnetPrefix = 10.77.1.0/26
```

For a VNet that already has the intended subnets, pass **their existing names**.
Matching CIDRs alone is not sufficient. For example, if they are named
`snet-agent-01` and `snet-pe-01`, set those names in both templates.
Otherwise Foundry attempts to create `agent-subnet` / `pe-subnet` over occupied
ranges and fails with `NetcfgSubnetRangesOverlap`.
**Do not delete working subnets to fix this error.**

The Foundry template must use the existing three DNS zones and create the private
endpoint DNS zone groups. It may create additional Foundry DNS zones separately.
Data access also requires private client connectivity and separately assigned
Entra roles.

Keep `firewallPrivateIp` empty unless an existing, reachable firewall is intended
to handle agent egress. The prerequisite template does not deploy a firewall or
route table. The Foundry template's private subnets require an explicit egress
path for any public outbound traffic.

## Source

`bicep/customer-prerequisites.bicep` reuses the dependent-resource module.
Data-service patterns derive from the
[Microsoft Foundry network-secured standard agent sample](https://github.com/microsoft-foundry/foundry-samples/tree/main/infrastructure/infrastructure-setup-bicep/15-private-network-standard-agent-setup).
The MIT license notice is included.
