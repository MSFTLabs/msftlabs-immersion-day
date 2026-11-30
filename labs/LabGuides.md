# MSFTLabs Immersion Day - Lab guides

Six labs that build a two-tier web app in Azure, monitor it, and hand its recovery to an Azure SRE Agent. You start from an empty resource group.

## Before you start

- [ ] You have your lab user name and Temporary Access Pass (TAP) from the handout. Sign in to `https://portal.azure.com` in Microsoft Edge as `${LabUserXXX}@msftlabs.org` with the TAP.
- [ ] The resource group `LAB-${LabUserXXX}` is already there and you're Owner on it. Use it for everything and don't create another one.
- [ ] Everything goes in Central US, which the portal shows as `(US) Central US`.
- [ ] The labs run from your lab desktop with PowerShell 7 and the Azure CLI. LAB04 also uses `ssh-keygen`. These guides and the files you upload are in `C:\labs`, in one folder per lab: `C:\labs\LAB03\assets`, `C:\labs\LAB04\assets` and `C:\labs\LAB06\assets`.
- [ ] You've picked your suffix (below) and written it down.

## Placeholders

The guides use three placeholders. Replace them with your own values wherever they appear.

| Placeholder       | Meaning                                      | Example value  |
| ----------------- | -------------------------------------------- | -------------- |
| `${LabUserXXX}` | your lab user name, with the capital letters | `LabUser001` |
| `${NNN}`        | the three-digit number of your lab user      | `001`        |
| `${suffix}`     | your initials plus birth year, lower case    | `bmm1979`    |

Names use them too, with the lab user name in lower case: `stlabuser${NNN}${suffix}` for the storage account, `kv-labuser${NNN}-${suffix}` for the key vault. Every resource you create gets the tag `LabUser` = `${LabUserXXX}`.

Storage account and key vault names are global and 3 to 24 characters long, and a Windows VM name is 15 at most ([Naming rules and restrictions for Azure resources](https://learn.microsoft.com/en-us/azure/azure-resource-manager/management/resource-name-rules)). Someone else may already hold the name you want, so you add a suffix. The SQL VM is `sql${NNN}${suffix}`, so keep the suffix to 9 characters or fewer.

Use the same suffix in every lab, because later labs find the resources by name. If a name is taken, change the suffix and use the new one from then on.

## Reading a guide

Do the labs in order. Each guide lists the resources it needs from the earlier labs. The letters in the circles on the screenshots match the letters in the step.

## The labs

- [LAB01 - Create Virtual Networking](LAB01/lab01.md): virtual network with `frontend`, `database` and `AzureBastionSubnet`, Azure Bastion, and two NSGs.
- [LAB02 - Storage Account, Secrets Management, and Log Collection](LAB02/lab02.md): storage account, Key Vault, Log Analytics workspace, diagnostic settings and RBAC roles.
- [LAB03 - SQL Server on a Windows VM](LAB03/lab03.md): SQL Server VM in the `database` subnet with managed identity roles, Entra sign-in and the eShopOnWeb databases.
- [LAB04 - Web tier: load balancer and two Ubuntu VMs](LAB04/lab04.md): public Standard load balancer and two zonal Ubuntu VMs that build and serve eShopOnWeb.
- [LAB05 - Observability: Resource Graph, telemetry, data collection, dashboards and alerts](LAB05/lab05.md): Resource Graph queries, Windows and Linux data collection rules, Change Tracking, a Grafana dashboard and alert rules.
- [LAB06 - Azure SRE Agent: investigate and recover](LAB06/lab06.md): Azure SRE Agent with a runbook, a custom agent and response plans for the LAB05 alerts.
