# Private Azure AI Foundry — Two-Stage Deployment

This package brings prerequisites and the adapted **Microsoft Foundry Template 15**
together in the [public deployment repository](https://github.com/Iditbnaya/azure-ai-private-prerequisites).
The portal buttons below load that repository's published `main` branch. Verify
the published revision and compiled templates before using them; editing a local
checkout does not update the hosted files.

| Stage | Source and portal artifacts | Scope |
|---|---|---|
| **1: prerequisites** | `bicep/prerequisites.bicep`, `bicep/prerequisites.bicepparam`, `bicep/prerequisites.json` | VNet, BYO Search/Storage/Cosmos DB and linked private DNS. **No agent/PE subnets, private endpoints or Foundry.** |
| **2: Template 15** | `bicep/main.bicep`, `bicep/main.bicepparam`, `bicep/azuredeploy.json` | Creates agent/PE subnets, private endpoints, Foundry account/project/model/capability hosts, connections and roles, reusing Stage 1 resources. |

Deploy in order, with a reviewed output-to-input handoff. This is a
production-oriented baseline, **not production certification, HA/DR guarantees
or evidence of deployment into your environment**. Preparing/publishing this
package does not perform an Azure deployment.

## Stage 1 — Prerequisites

[![Deploy Stage 1 prerequisites to Azure](https://raw.githubusercontent.com/Azure/azure-quickstart-templates/master/1-CONTRIBUTION-GUIDE/images/deploytoazure.svg?sanitize=true)](https://portal.azure.com/#create/Microsoft.Template/uri/https%3A%2F%2Fraw.githubusercontent.com%2FIditbnaya%2Fazure-ai-private-prerequisites%2Fmain%2Fbicep%2Fprerequisites.json)

Deploy the VNet and BYO data services needed before a private Foundry deployment.
**This template does not create agent/PE subnets or private endpoints: the later
Foundry template creates them. It does not deploy Foundry itself.**
No subscription IDs, customer resource IDs or credentials are embedded.

## What it deploys

| Resource | Configuration |
|---|---|
| VNet | `10.77.0.0/23` by default, with no subnets; optionally reuse an existing VNet without modification |
| Azure AI Search | Standard, three replicas and one partition by default, managed identity; sizing configurable |
| Storage | StorageV2, Standard_ZRS by default (configurable), HTTPS/TLS1.2 only, no public blobs |
| Cosmos DB | NoSQL account, Session consistency, one region; zone redundancy opt-in where supported |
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
incur Azure charges; the three-replica Search default costs more than a one-replica
demo. These settings are a deployment baseline, not production certification or
HA/DR sizing for a particular workload. See [production acceptance](#production-acceptance).

## Before deploying

1. Select an explicit subscription, RG and location. Use an approved existing RG
   and scoped Contributor/custom deployment permissions; shared network/DNS
   resources may require additional scoped roles. This stage creates no RBAC
   assignments. Data-plane Entra roles must be assigned separately.
2. Register `Microsoft.Network`, `Microsoft.Storage`, `Microsoft.Search` and
   `Microsoft.DocumentDB` if needed. Before Stage 2, also register
   `Microsoft.App`, `Microsoft.CognitiveServices`, `Microsoft.ManagedIdentity`
   and `Microsoft.Resources`; confirm `Microsoft.ContainerService` requirements
   for the selected agent service. Provider registration is a subscription-level prerequisite;
   this template creates only resource-group resources.
3. Set `location` explicitly to a region supported by every selected resource/SKU.
   Sweden Central in the example parameter file is an example, not a region lock
   or evidence of tenant-specific availability. Confirm policy and quota.
4. For a new VNet, leave `useExistingVnet = false`. For an existing VNet, set
   `useExistingVnet = true` and its exact `vnetName`. The existing VNet must be in
   the selected resource group and contain the planned subnet address ranges.
   After Foundry creates subnets, use `useExistingVnet = true` for prerequisite
   reruns so the VNet and its subnets are not rewritten.
5. Choose two disjoint subnet ranges contained in the VNet. These parameters are
   handoff values only; no subnets are created here.

For Stage 2, the deployment identity also needs scoped
`Microsoft.Authorization/roleAssignments/write` permission (for example Role
Based Access Control Administrator) wherever roles are assigned. Shared-resource
operations need scoped Network Contributor/Private DNS Zone Contributor or
equivalent custom permissions on the VNet, DNS zones and links, including other
subscriptions. Provider registration and cross-scope access are not implied by
RG Contributor. Test managed-identity data roles separately; management-plane
access alone does not grant Blob/Search/Cosmos/Foundry data access.

The default data names use a deterministic resource-group hash plus `nameSuffix`.
For a global name collision, change `nameSuffix` from `01` to `02`, then `03`, etc.,
or supply explicit unique names. Retain the final suffix/names for every rerun.
The portal template does not automatically check or retry global names.
Custom `resourcePrefix` must contain lowercase letters/digits and be at most
seven characters; `nameSuffix` should be two digits.

### Stage 1 portal

Use the Stage 1 button, select the intended subscription and existing RG, and
set `location`, names, disjoint CIDRs and sizing explicitly. The compiled JSON
embeds its module; it does not load private Bicep source. Validate and approve
what-if against the corresponding published revision before deploying. After
completion, open **Deployment → Outputs** and retain the handoff values privately.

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

### Stage 1 CLI

From an authorized local checkout, copy
`bicep/prerequisites.bicepparam` to a private environment-specific file.
Do not publish its actual IDs. The example assumes the RG already exists.
Replace all placeholders and review names, CIDRs and sizing:

Confirm the private copy is excluded with `git check-ignore` before adding
environment values; add a local exclude rule if necessary. The `.local` name
alone does not keep a file out of Git.

```powershell
$subscription = '<your-subscription-id>'
$resourceGroup = '<your-resource-group>'
$location = '<supported-azure-region>'
$parameters = '.\bicep\prerequisites.local.bicepparam'
# Copy prerequisites.bicepparam beside its source and edit the private copy first.
az account set --subscription $subscription
az group show --subscription $subscription --name $resourceGroup --query '{name:name,location:location}' -o json
az bicep lint --file .\bicep\prerequisites.bicep
az bicep build --file .\bicep\prerequisites.bicep --stdout > $null
az deployment group validate --subscription $subscription --resource-group $resourceGroup --template-file .\bicep\prerequisites.bicep --parameters $parameters --parameters location=$location
az deployment group what-if --subscription $subscription --resource-group $resourceGroup --template-file .\bicep\prerequisites.bicep --parameters $parameters --parameters location=$location
# Only after approval of the what-if:
az deployment group create --subscription $subscription --resource-group $resourceGroup --name private-ai-prerequisites --mode Incremental --template-file .\bicep\prerequisites.bicep --parameters $parameters --parameters location=$location
az deployment group show --subscription $subscription --resource-group $resourceGroup --name private-ai-prerequisites --query properties.outputs -o json
```

Review what-if before deploying. Azure may report default/read-only fields as
modifications; distinguish those from real changes. Stop on unexpected deletes,
replacement, public/key authentication enablement, VNet/subnet changes or scope
changes. Do not use Complete mode. After deployment, retain the exact suffix,
names, output IDs and reviewed parameters privately for repeatable reruns.

## Stage 2 — Template 15 Foundry

[![Deploy Stage 2 Template 15 to Azure](https://raw.githubusercontent.com/Azure/azure-quickstart-templates/master/1-CONTRIBUTION-GUIDE/images/deploytoazure.svg?sanitize=true)](https://portal.azure.com/#create/Microsoft.Template/uri/https%3A%2F%2Fraw.githubusercontent.com%2FIditbnaya%2Fazure-ai-private-prerequisites%2Fmain%2Fbicep%2Fazuredeploy.json)

This button loads **this package's** published adapted Template 15, not the
different upstream repository's template. Stage 2 creates a new Foundry account,
project and model deployment; it is not an existing-Foundry-account upgrade
template. Supply the Stage 1 IDs to avoid inadvertently creating a second set
of data services or a second VNet.

### Required output-to-input handoff

Use the prerequisite resource IDs, subnet names/prefixes and DNS resource-group
mapping from `foundryParameters` in the separately reviewed Foundry deployment.
It is a values object, not an ARM parameters file.

| Stage 1 output | Stage 2 input | Requirement |
|---|---|---|
| `foundryParameters.location` | `location` | Same actual VNet/resource region; RG metadata location alone is not sufficient. |
| `existingVnetResourceId` | `existingVnetResourceId` | Full VNet ARM ID, including its subscription and RG. Do not leave blank. |
| `vnetAddressPrefix` | `vnetAddressPrefix` | Approved VNet range; cannot replace subnet containment checks. |
| `agentSubnetName`, `agentSubnetPrefix` | Same parameter names | Exact planned/existing agent subnet name and CIDR. |
| `peSubnetName`, `peSubnetPrefix` | Same parameter names | Exact planned/existing PE subnet name and CIDR. |
| `aiSearchResourceId` | `aiSearchResourceId` | Full existing Search ARM ID, not its hostname. |
| `azureStorageAccountResourceId` | `azureStorageAccountResourceId` | Full existing Storage ARM ID, not an account key. |
| `azureCosmosDBAccountResourceId` | `azureCosmosDBAccountResourceId` | Full existing Cosmos account ARM ID. |
| `dnsZonesSubscriptionId` | `dnsZonesSubscriptionId` | Subscription containing the reused DNS zones. |
| `foundryParameters.existingDnsZones` | `existingDnsZones` | Zone FQDN → **RG name**, not zone resource ID. |

Also set the new account prefix (`aiServices`), project name, model
name/version/SKU/capacity and supported location deliberately. Quota/availability
must be checked for the model as well as the underlying services.

The Stage 1 mapping normally looks like this (replace the generic RG placeholder):

```json
{
  "privatelink.search.windows.net": "<prerequisites-resource-group>",
  "privatelink.blob.core.windows.net": "<prerequisites-resource-group>",
  "privatelink.documents.azure.com": "<prerequisites-resource-group>",
  "privatelink.services.ai.azure.com": "",
  "privatelink.openai.azure.com": "",
  "privatelink.cognitiveservices.azure.com": ""
}
```

Keep the three data zone mappings nonempty so Stage 2 reuses Stage 1 DNS.
Empty Foundry-zone mappings let Stage 2 create those zones in the Foundry RG
and link them to the VNet. For pre-existing Foundry zones, supply their actual RG
names instead. All reused zones use the single `dnsZonesSubscriptionId`; this
interface cannot describe existing zones spread across multiple subscriptions.
Do not create duplicate competing zones for the same namespace.

For a fresh VNet, the default handoff matches the Foundry template's default names:

```text
agentSubnetName = agent-subnet
peSubnetName = pe-subnet
agentSubnetPrefix = 10.77.0.0/24
peSubnetPrefix = 10.77.1.0/26
```

For a VNet that already has the intended subnets, pass **their existing names**.
Matching CIDRs alone is not sufficient. For example, if they are named
`workload-agent` and `workload-private-endpoints`, set those names in both templates.
Otherwise Foundry attempts to create `agent-subnet` / `pe-subnet` over occupied
ranges and fails with `NetcfgSubnetRangesOverlap`.
**Do not delete working subnets to fix this error.**

The Foundry template must use the existing three DNS zones and create the private
endpoint DNS zone groups. It may create additional Foundry DNS zones separately.
Data access also requires private client connectivity and separately assigned
Entra roles. Verify private DNS from the consuming VNet and on-premises clients;
VNet links alone do not configure enterprise DNS forwarding or VPN/ExpressRoute.

Keep `firewallPrivateIp` empty unless an existing, reachable firewall is intended
to handle agent egress. The prerequisite template does not deploy a firewall or
route table. The Foundry template's private subnets require an explicit egress
path for any public outbound traffic.

### Resource-group, location and routing choices

**Simplest path:** use the same subscription, RG and location for both stages.
Stage 1's VNet/data/zones are reused directly; Stage 2 places new Foundry resources
and private endpoints in that RG.

**Separated platform/workload RGs:** Stage 2 can target a different Foundry RG.
The full `existingVnetResourceId` still selects the Stage 1 VNet's subscription/RG;
subnet changes and the optional agent UDR are scoped to that VNet RG, not inferred
from the Foundry RG. Private endpoint resources are created in the Foundry
deployment RG and attach to the selected VNet's PE subnet. Data-service IDs and
DNS mappings retain their original scopes. The identity must have permissions
in every involved scope, and the selected `location` must match the VNet region.
Changing the Foundry RG does not require deleting/recreating the VNet or putting
its RG name into every DNS mapping.

Neither stage creates a firewall, peering, VPN/ExpressRoute, NAT or enterprise DNS
forwarding. With `firewallPrivateIp` nonempty, Stage 2 creates an agent-subnet
default route to that **existing** firewall; approve reachability, peering,
return routing and DNS before use. An empty value means no template-created
firewall route, **not automatic internet access**: private subnets have implicit
outbound access disabled. Provide an approved supported egress design for runtime,
authentication and selected tools/evaluation/telemetry dependencies. Private
endpoint and service-managed flows do not all pass through that default route.

### Stage 2 portal

Use the Stage 2 button only after Stage 1 succeeds and its outputs are reviewed.
Select the approved Foundry subscription/RG, set the handoff table inputs,
configure model and egress settings, then validate/approve what-if against the
published template. A portal JSON deployment is not automatically populated
from a previous deployment's outputs; copy the values explicitly. Check that
the plan reuses the intended data services/VNet/zones and creates only approved
Foundry resources, subnets/endpoints and role assignments.

### Stage 2 CLI

From the package root, copy `bicep/main.bicepparam` beside its source as
`bicep/main.local.bicepparam`, verify Git exclusion, and edit it with the handoff
table values plus the approved model/network settings. Its `using './main.bicep'`
line must remain valid. Read the Stage 1 handoff locally:

```powershell
$stage1Outputs = az deployment group show --subscription $subscription --resource-group $resourceGroup --name private-ai-prerequisites --query properties.outputs -o json | ConvertFrom-Json
$handoff = $stage1Outputs.foundryParameters.value
$handoff | ConvertTo-Json -Depth 10 # Contains environment IDs: retain privately.
```

`$handoff` is an inspection/copy source, not a deployable parameter file. Populate
the reviewed Stage 2 file before running these commands:

```powershell
$foundrySubscription = $subscription # Or the separately approved subscription ID
$foundryResourceGroup = $resourceGroup # Or the separately approved Foundry RG
$stage2Parameters = '.\bicep\main.local.bicepparam'
az bicep lint --file .\bicep\main.bicep
az bicep build --file .\bicep\main.bicep --stdout > $null
az deployment group validate --subscription $foundrySubscription --resource-group $foundryResourceGroup --template-file .\bicep\main.bicep --parameters $stage2Parameters --parameters location=$location
az deployment group what-if --subscription $foundrySubscription --resource-group $foundryResourceGroup --template-file .\bicep\main.bicep --parameters $stage2Parameters --parameters location=$location
# Only after approval of exact scopes, handoff, role changes and what-if:
az deployment group create --subscription $foundrySubscription --resource-group $foundryResourceGroup --name private-foundry --mode Incremental --template-file .\bicep\main.bicep --parameters $stage2Parameters --parameters location=$location
```

Stop on unexpected deletes/replacements, public/key-auth enablement, unrelated
network changes or scope changes. Incremental mode does not guarantee that
property updates are nondestructive. Do not enable local authentication to work
around an unsupported portal feature without a separate approved exception.

## Repeatability

Retain Stage 1 final suffix/names and reuse the same resource IDs. After Stage 2
creates subnets, rerun Stage 1 with `useExistingVnet = true`; do not overwrite
the populated VNet with a fresh-VNet declaration. Preserve exact subnet names
and CIDRs on Stage 2 reruns.

New Stage 2 names are deterministic for a stable RG/account prefix with an empty
`deploymentTimestamp`. An existing deployment created with a timestamp seed
must keep its original nonempty seed; changing the seed, RG or account prefix
can create new resources. Do not use a new timestamp as an upgrade strategy.
Record approved parameters/what-if evidence privately, test changes in
nonproduction and take supported backups before risky changes.

## Production acceptance

- Verify PE approval, service public-access/local-auth settings, private DNS from
  actual clients and agent paths, and managed-identity data operations. Validate
  existing BYO resource settings; supplying an ID does not prove compatibility
  or automatically harden that resource. Unauthorized/public access must fail.
- Provide VPN/ExpressRoute or approved private runners, conditional DNS forwarding,
  egress allow rules and return routing. VNet links/PEs alone do not provide client
  connectivity or a complete deny-all firewall policy.
- Size Search SKU/replicas/partitions, Storage redundancy, Cosmos capacity and
  model TPM using workload tests. Three Search replicas cost more than a demo
  configuration and do not alone certify all SLA conditions. Cosmos remains
  single-region with zone redundancy opt-in; Storage ZRS is not cross-region DR.
- Define SLOs/RTO/RPO, backup/restore and regional recovery. HA/DR, alternate model
  capacity and failover drills require a separate tested design.
- Add diagnostic settings, monitored Log Analytics/Application Insights, health/
  capacity/security alerts, budgets, incident ownership and retention/privacy
  controls. These stages do not deliver a complete monitoring/SRE solution.
- Keep demos, temporary auth exceptions and full prompt/response capture separate
  from production. Do not commit real IDs, endpoints, credentials, document data,
  local parameter files or deployment screenshots.

## Publication and cleanup

This public package is a reviewed source snapshot, not permission to publish a
private working repository or its history. Local edits, ignored files and Git
history require separate privacy/rights review; portal buttons always execute the
hosted revision. The preparation task does not perform Azure deployments.
Cleanup requires explicit approval of the subscription/RG and all shared-resource
ownership; do not delete the prerequisites RG while Stage 2 depends on it.

## Source

`bicep/prerequisites.bicep` and `bicep/main.bicep` share network-secured modules.
`prerequisites.json` and `azuredeploy.json` are their respective compiled portal
artifacts; keep them synchronized with the reviewed Bicep revision.
The Foundry/data-service patterns derive from the
[Microsoft Foundry network-secured standard agent sample](https://github.com/microsoft-foundry/foundry-samples/tree/main/infrastructure/infrastructure-setup-bicep/15-private-network-standard-agent-setup).
The MIT license notice is included.
