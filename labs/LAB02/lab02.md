# LAB02 - Storage Account, Secrets Management, and Log Collection

[Lab guides](../LabGuides.md) | [Previous: LAB01 - Create Virtual Networking](../LAB01/lab01.md) | [Next: LAB03 - SQL Server on a Windows VM](../LAB03/lab03.md)

You create a storage account with a `scripts` container, a key vault and a Log Analytics workspace, then send logs and metrics from your two NSGs, your VNet and the storage account to the workspace.

LAB03 and LAB04 download their scripts from the storage account and keep their secrets in the key vault. The later labs send their data to the workspace, and LAB05 queries it. You and the VMs reach the storage account and the key vault through Azure roles, not account keys or access policies, and the steps below explain each role as you assign it.

## Before you start

- [ ] Signed in to `https://portal.azure.com` as `${LabUserXXX}@msftlabs.org`.
- [ ] LAB01 is complete. `labuser${NNN}-vnet`, `frontend-nsg` and `database-nsg` exist in your resource group `LAB-${LabUserXXX}`.
- [ ] You've picked your suffix: your initials plus birth year, in lower case, 9 characters or fewer. Use the same suffix in every lab.

Replace these placeholders with your own values wherever they appear:

| Placeholder     | Meaning                                      | Example value |
| --------------- | -------------------------------------------- | ------------- |
| `${LabUserXXX}` | your lab user name, with the capital letters | `LabUser001`  |
| `${NNN}`        | the three-digit number of your lab user      | `001`         |
| `${suffix}`     | your initials plus birth year, lower case    | `bmm1979`     |

Storage account and key vault names are global, so Azure rejects a name that any other customer already uses. Your lab user number plus your suffix makes the name yours. The later labs find your resources by name, which is why every lab uses the same suffix. Both names can be 24 characters long. `kv-labuser${NNN}-` takes 14 of them, which leaves 10 for the suffix, and the SQL VM name `sql${NNN}${suffix}` in LAB03 can be 15 characters long, which leaves 9. That's where the 9-character limit comes from ([Naming rules and restrictions for Azure resources](https://learn.microsoft.com/en-us/azure/azure-resource-manager/management/resource-name-rules)).

---

## 2a. Storage account

- [ ] 1. Open **Storage accounts** and select **Create**

  ![Create a storage account wizard on the Basics tab: the resource group LAB-LabUser001 is selected (A), the Storage account name field is empty (B), and the Primary service dropdown is empty (C)](images/01-storage-basics-top.png)

  1. In the search box at the top of the portal, type `Storage accounts`, then select **Storage accounts** under **Services**.
  2. On the **Storage accounts** page, select **Create**. The **Create a storage account** wizard opens on the **Basics** tab.
  3. Open the **Resource group** list (A) and select `LAB-${LabUserXXX}`. Don't select **Create new**: your group already exists.
  4. Under **Instance details**, select the **Storage account name** field (B) and type `stlabuser${NNN}${suffix}`, with the placeholders replaced by your values.
  5. Leave **Region** and **Primary service** (C) alone for now. Step 2 sets them.

  ```text
  stlabuser${NNN}${suffix}
  ```

  Verify that **Resource group** shows `LAB-${LabUserXXX}` and that the name field has no red error.

  ![The Storage account name field in red with the message that stlabuser001bmm1979 is already taken](images/03-storage-name-taken.png)

  If you see **The storage account name '...' is already taken**, another customer already uses that name. Pick a different suffix, keep the rest of the name, and use the new suffix in every lab.

  A storage account contains all of your Azure Storage data objects: blobs, files, queues and tables. It gives them one namespace that's reachable over HTTP or HTTPS from anywhere ([Overview of storage accounts](https://learn.microsoft.com/en-us/azure/storage/common/storage-account-overview)).

  You use only the blob part. Blob Storage holds unstructured data such as text and binary files, each one a blob, and a container groups blobs the way a directory groups files ([Introduction to Azure Blob Storage](https://learn.microsoft.com/en-us/azure/storage/blobs/storage-blobs-introduction)). Step 9 creates the `scripts` container that LAB03 and LAB04 upload their files to.

  The name is 3 to 24 characters, lowercase letters and numbers only, and unique within Azure ([Naming rules and restrictions for Azure resources](https://learn.microsoft.com/en-us/azure/azure-resource-manager/management/resource-name-rules)). `stlabuser${NNN}` takes 12 characters, so any suffix within the 9-character limit fits. With the example values, `stlabuser001bmm1979` is 19 characters.

  > **Would you like to know more?** [Overview of storage accounts](https://learn.microsoft.com/en-us/azure/storage/common/storage-account-overview)

---

- [ ] 2. Set region, service, workload, performance and redundancy

  ![Basics tab filled in: name (A), region Central US (B), Primary service Azure Blob Storage (C), Primary workload General purpose (D), Performance Standard, and Redundancy Locally redundant storage (E)](images/02-storage-basics-filled.png)

  Still on **Basics**, under **Instance details**, set these in this order:

  1. Check **Region** (B). It shows `(US) Central US`. If it doesn't, open the list and select it.
  2. Open **Primary service** (C) and select `Azure Blob Storage or Azure Data Lake Storage`. The **Primary workload** list (D) appears under it.
  3. Open **Primary workload** (D) and select **General purpose** under **Other**. The portal describes it as "Best for custom storage configurations, with non-workload-specific defaults" and recommends Standard performance for it.
  4. Under **Performance**, leave **Standard** selected (the default).
  5. Open **Redundancy** (E). Picking the workload reset it to `Geo-redundant storage (GRS)` with **Make read access to data available in the event of regional unavailability** checked, which is RA-GRS. Select `Locally redundant storage (LRS)`. The read-access checkbox goes away.

  Verify that **Redundancy** reads `Locally redundant storage (LRS)` and that your screen matches the screenshot above.

  If **Redundancy** is back on `Geo-redundant storage (GRS)`, you changed the workload after setting it. Select `Locally redundant storage (LRS)` again.

  Central US is the region every resource in these labs uses, and the region you choose can affect billing. **Primary service** tells the wizard what you plan to store so it can show relevant guidance, and picking one doesn't stop you using the account for other services. You pick Blob Storage because the scripts are blobs ([Create an Azure storage account](https://learn.microsoft.com/en-us/azure/storage/common/storage-account-create)).

  The **Primary workload** list fills in the settings that suit that kind of workload, and you can change them afterwards. The scripts match none of the specific workloads in it, so **General purpose** is the one that fits.

  ![The Primary workload dropdown listing AI Agent inferencing, Fine tune a model, Big Data Analytics, Backup and archive, and General purpose, each with a description](images/04-storage-primary-workload-options.png)

  Standard performance is the general-purpose v2 account type, which Microsoft recommends for most scenarios. Premium is for scenarios that need low latency, and a few small script files don't ([Create an Azure storage account](https://learn.microsoft.com/en-us/azure/storage/common/storage-account-create)).

  Redundancy is how many copies of your data Azure keeps and where. Azure Storage always keeps multiple copies to protect against hardware failures, power or network outages and large-scale disasters, and the options differ in where the copies live ([Azure Storage redundancy](https://learn.microsoft.com/en-us/azure/storage/common/storage-redundancy)).

  ![The Redundancy dropdown listing LRS, GRS, ZRS and GZRS, each with a one-line recommendation](images/05-storage-redundancy-options.png)

  - Locally redundant storage (LRS) keeps the copies in one datacenter in the primary region. Its durability over a year is at least 99.999999999% (11 nines) and there's no second region. It's the lowest-cost option and the least durable, because a fire or flood in that datacenter can lose every copy.
  - Zone-redundant storage (ZRS) keeps the copies in three or more availability zones in the primary region, with at least 12 nines. Data stays readable and writable if one zone fails, but on its own it might not protect against a regional disaster.
  - Geo-redundant storage (GRS) is LRS in the primary region plus an asynchronous copy in a secondary region hundreds of miles away. Durability is at least 16 nines, and you can read the secondary only after a failover. Because the copy is asynchronous, a regional failure can lose the most recent writes.
  - Geo-zone-redundant storage (GZRS) does the same with ZRS in the primary region, so it has the same 16 nines, the same failover-only reads and the same risk to recent writes.
  - RA-GRS and RA-GZRS are GRS and GZRS with read access to the secondary turned on, so you can read it at any time. In the portal that's the **Make read access to data available in the event of regional unavailability** checkbox ([Azure Storage redundancy](https://learn.microsoft.com/en-us/azure/storage/common/storage-redundancy), [Create an Azure storage account](https://learn.microsoft.com/en-us/azure/storage/common/storage-account-create)).

  You pick LRS because the files in this account are copies of ones in the labs' `assets` folders, so losing them costs you an upload, and Microsoft suggests LRS for data you can reconstruct if it's lost ([Azure Storage redundancy](https://learn.microsoft.com/en-us/azure/storage/common/storage-redundancy)).

  > **Would you like to know more?** [Azure Storage redundancy](https://learn.microsoft.com/en-us/azure/storage/common/storage-redundancy)

---

- [ ] 3. Review the Advanced tab and leave the defaults

  ![Advanced tab: Enable hierarchical namespace, Allow cross-tenant replication and the Access tier options outlined](images/06-storage-advanced.png)

  1. Select the **Advanced** tab in the list on the left.
  2. Change nothing on this tab.
  3. Select the **Networking** tab (step 4).

  Verify that **Access tier** is **Hot** and **Enable hierarchical namespace** is unchecked.

  Hierarchical namespace stays off. You turn it on to use the account for Azure Data Lake Storage workloads, and the `scripts` container is plain blob storage. Cross-tenant replication stays off, so objects can't be replicated to another Microsoft Entra tenant. The access tier stays on Hot, the default for frequently accessed data. Cool is for infrequently accessed data ([Create an Azure storage account](https://learn.microsoft.com/en-us/azure/storage/common/storage-account-create)).

---

- [ ] 4. Review the Networking tab and leave the defaults

  ![Networking tab: Public network access Enable, scope Enable from all networks, and Routing preference Microsoft network routing](images/07-storage-networking.png)

  1. Select the **Networking** tab in the list on the left.
  2. Change nothing on this tab. Leave **Private endpoint** empty and don't select **Add private endpoint**.
  3. Select the **Data protection** tab (step 5).

  Verify that **Public network access scope** is **Enable from all networks**.

  Public network access stays on **Enable from all networks**, so the account's public address, `stlabuser${NNN}${suffix}.blob.core.windows.net`, accepts connections from any network. The VMs in LAB03 and LAB04 download their scripts from that address, which is why it stays open. What keeps everyone else out is authorization. Every request needs a Microsoft Entra identity with a data role, which steps 6 and 10 set up. The other choices are `Disable` and `Secure by perimeter (Most restricted)` ([Create an Azure storage account](https://learn.microsoft.com/en-us/azure/storage/common/storage-account-create)).

  ![Networking tab with Enable from selected virtual networks and IP addresses selected, showing the Virtual network subscription, Virtual network and IPv4 Addresses sections](images/08-storage-networking-selected-networks.png)

  Selecting **Enable from selected virtual networks and IP addresses** adds **Virtual network subscription**, **Virtual network** and **IPv4 Addresses**. If you opened it to look, select **Enable from all networks** again. A private endpoint would give the account a private IP address in your virtual network, so traffic stays on your network ([Create an Azure storage account](https://learn.microsoft.com/en-us/azure/storage/common/storage-account-create)). Routing preference stays on `Microsoft network routing`, the default for a new account.

---

- [ ] 5. Review the Data protection tab and leave the defaults

  ![Data protection tab: soft delete for blobs and containers are on with 7 days, versioning and change feed are off](images/09-storage-data-protection.png)

  1. Select the **Data protection** tab in the list on the left.
  2. Change nothing on this tab.
  3. Select the **Security** tab (step 6).

  Verify that blob and container soft delete are on with 7 days.

  Soft delete keeps deleted blobs and containers for a retention period, 7 days here, so you can restore them. Microsoft recommends both, each with a minimum of seven days. Versioning and the change feed stay off because you can upload these files again. Versioning saves the previous state of a blob when it's overwritten, and the change feed logs every change to every blob ([Create an Azure storage account](https://learn.microsoft.com/en-us/azure/storage/common/storage-account-create)).

---

- [ ] 6. Turn off storage account key access on the Security tab

  ![Security tab: Allow enabling anonymous access unchecked (A), Enable storage account key access unchecked (B), and Default to Microsoft Entra authorization in the Azure portal checked (C)](images/10-storage-security.png)

  1. Select the **Security** tab in the list on the left.
  2. Check that **Allow enabling anonymous access on individual containers** (A) is unchecked.
  3. Clear **Enable storage account key access** (B). The default is checked, so this is a change you make.
  4. Select **Default to Microsoft Entra authorization in the Azure portal** (C). The default is unchecked, so this is a change you make.
  5. Leave every other setting on its default.

  Verify that (B) is unchecked and (C) is checked, and that your tab matches the screenshot.

  A storage account accepts two kinds of request by default: ones authorized with Microsoft Entra credentials, and ones authorized with an account access key (Shared Key). Whoever holds a key can reach all the data in the account. Microsoft Entra ID is the directory your `${LabUserXXX}@msftlabs.org` account lives in, and Microsoft recommends it because it's more secure and easier to use. With **Enable storage account key access** cleared, Azure Storage rejects every request authorized with the account keys, so only Entra-authorized requests succeed ([Prevent Shared Key authorization](https://learn.microsoft.com/en-us/azure/storage/common/shared-key-authorization-prevent)).

  Azure role-based access control (Azure RBAC) is how an Entra identity gets access once keys are gone. It manages who has access to Azure resources and what they can do with them: you give an identity a role, which is a set of permissions, at a scope such as one storage account ([What is Azure role-based access control (Azure RBAC)?](https://learn.microsoft.com/en-us/azure/role-based-access-control/overview)). Step 10 gives you a data role on this account, and the VMs in the later labs get theirs, so nothing in these labs needs a key.

  Ticking **Default to Microsoft Entra authorization in the Azure portal** makes the portal use your Entra sign-in when you open blob data. It sets only the default, so a user can still switch methods, but with key access off there's no key method left to switch to ([Choose how to authorize access to blob data](https://learn.microsoft.com/en-us/azure/storage/blobs/authorize-data-operations-portal)).

  Leave **Allow enabling anonymous access on individual containers** unchecked. Microsoft recommends disabling it, and disabling it prevents all anonymous access ([Create an Azure storage account](https://learn.microsoft.com/en-us/azure/storage/common/storage-account-create)).

---

- [ ] 7. Review the Encryption tab and leave the defaults

  ![Encryption tab: Encryption type Microsoft-managed keys, support for customer-managed keys limited to blobs and files, infrastructure encryption unchecked](images/11-storage-encryption.png)

  1. Select the **Encryption** tab in the list on the left.
  2. Change nothing on this tab.
  3. Select the **Tags** tab (step 8).

  Verify that **Encryption type** is **Microsoft-managed keys (MMK)**.

  Encryption type stays on Microsoft-managed keys, the default. Azure encrypts the data with keys that Microsoft manages, and you can choose to manage encryption with your own keys instead ([Create an Azure storage account](https://learn.microsoft.com/en-us/azure/storage/common/storage-account-create)).

  ![Encryption tab with Customer-managed keys selected, showing the key vault warning, Encryption key, Key store type, Key and User-assigned identity fields](images/12-storage-encryption-cmk.png)

  Selecting **Customer-managed keys (CMK)** adds an **Encryption key** and a **User-assigned identity** to authorize access to the key vault that holds the key. The portal warns that soft delete and purge protection get enabled on that key vault and can't be disabled, because most services that integrate with Key Vault, such as Storage, require purge protection ([Azure Key Vault soft-delete](https://learn.microsoft.com/en-us/azure/key-vault/general/soft-delete-overview)). Don't select it here. If you opened it to look, select **Microsoft-managed keys (MMK)** again.

---

- [ ] 8. Add the tag, then create the account

  ![Tags tab with LabUser = LabUser001 entered](images/13-storage-tags.png)

  1. Select the **Tags** tab in the list on the left.
  2. In the first row, select the **Name** field and type `LabUser`. If a matching suggestion appears, select it.
  3. In the **Value** field of the same row, type your lab user name.

  ```text
  LabUser
  ```

  ```text
  ${LabUserXXX}
  ```

  4. Select **Review and create** at the bottom of the page. The **Review + create** tab opens.
  5. Select **Create**. The deployment page opens.

  ![The deployment Overview page showing Your deployment is complete, with Go to resource highlighted (A)](images/14-storage-deployment-complete.png)

  6. When the page says **Your deployment is complete**, select **Go to resource** (A).

  Verify that the deployment page says **Your deployment is complete**, and that **Go to resource** opens your storage account.

  A tag is a name and value attached to a resource, here the owner. Tags are key-value pairs that help you identify resources by whatever matters to your organization. Azure doesn't copy tags from a resource group or a subscription down to the resources in it, so each resource needs its own, which is why every resource in these labs gets `LabUser` = `${LabUserXXX}`. Tag values are stored as plain text and can show up in cost reports and monitoring logs, so never put a sensitive value in one ([Use tags to organize your Azure resources](https://learn.microsoft.com/en-us/azure/azure-resource-manager/management/tag-resources)).

---

- [ ] 9. Create the `scripts` container

  ![The storage account Containers page with Add container highlighted (A) and the existing containers $logs and scripts in the list](images/15-storage-containers-list.png)

  1. In the storage account's left menu, expand **Data storage** and select **Containers**.
  2. In the toolbar, select **Add container** (A). The **New container** pane opens on the right.

  ![The New container pane with the name scripts (A), the anonymous access level locked to Private, and the Create button (B)](images/16-storage-new-container.png)

  3. In **Name** (A), type `scripts`.
  4. Leave **Anonymous access level** as it is. It's greyed out on `Private (no anonymous access)`.
  5. Select **Create** (B).

  ```text
  scripts
  ```

  Verify that `scripts` appears in the container list with **Anonymous access level** `Private`. A `$logs` container is listed as well.

  A container groups blobs the way a directory groups files. `scripts` stays empty for now: LAB03 and LAB04 each upload their own files into it, and their VMs download them from here. Container names are 3 to 63 characters, lowercase letters, numbers and hyphens, starting with a lowercase letter or a number, with no consecutive hyphens ([Naming rules and restrictions for Azure resources](https://learn.microsoft.com/en-us/azure/azure-resource-manager/management/resource-name-rules)).

  The **Anonymous access level** field is greyed out on `Private (no anonymous access)` because anonymous access is disabled on the account, which is the **Allow enabling anonymous access** checkbox you left unchecked in step 6.

  `$logs` is the container that classic Storage Analytics logging writes to. Azure creates it when certain account properties, such as soft delete, are set, so it was already there before you added `scripts` ([Azure Storage analytics logging](https://learn.microsoft.com/en-us/azure/storage/common/storage-analytics-logging)).

---

- [ ] 10. Give yourself the Storage Blob Data Contributor role

  ![Access Control (IAM) for the storage account with Add role assignment highlighted (A)](images/17-storage-iam.png)

  1. In the storage account's left menu, select **Access Control (IAM)**.
  2. In the **Grant access to this resource** card, select **Add role assignment** (A). You can also select **Add** > **Add role assignment** in the toolbar ([Assign Azure roles using the Azure portal](https://learn.microsoft.com/en-us/azure/role-based-access-control/role-assignments-portal)). The **Add role assignment** page opens.

  ![Add role assignment, Role tab: the search box with Storage Blob Data Contributor (A), the matching row, and Next (B)](images/18-storage-role-select.png)

  3. On the **Role** tab, stay on **Job function roles**. In the search box (A), type the role name below.
  4. Select the **Storage Blob Data Contributor** row, then select **Next** (B).

  ```text
  Storage Blob Data Contributor
  ```

  ![Add role assignment, Members tab: User, group, or service principal selected and LabUser001 listed as a member, with Review + assign (A)](images/19-storage-role-members.png)

  5. On **Members**, select **Select members**, search for `${LabUserXXX}`, select your lab user in the results, and choose **Select**.
  6. Select **Review + assign** (A). On the **Review + assign** tab, select **Review + assign** (A) again to create the assignment. Skip **Conditions**.

  Verify that the **Members** list shows your lab user, and that **Access Control (IAM)** > **Role assignments** on the storage account lists `Storage Blob Data Contributor` for your lab user. Then select **Data storage** > **Containers** > `scripts`. The page shows `Microsoft Entra user Account` as the authentication method and an empty blob list, with no error.

  If you see an error and no blob list, the role isn't active yet. A new role assignment can take up to 10 minutes to take effect ([Troubleshoot Azure RBAC](https://learn.microsoft.com/en-us/azure/role-based-access-control/troubleshooting)). Reload the page after a few minutes.

  Owner gives you full control of the resources in your resource group, but Azure splits operations into two kinds. The control plane manages the resources themselves, such as creating a storage account. The data plane uses what's inside them, such as reading and writing blobs ([Azure control plane and data plane](https://learn.microsoft.com/en-us/azure/azure-resource-manager/management/control-plane-and-data-plane)). To read or write blob data with your Entra account you need a data role such as Storage Blob Data Reader or Storage Blob Data Contributor, plus Reader or above on the account so you can browse to it in the portal ([Choose how to authorize access to blob data](https://learn.microsoft.com/en-us/azure/storage/blobs/authorize-data-operations-portal)). You pick Contributor because it reads, writes and deletes containers and blobs, and you upload files to this container in LAB03 and LAB04 ([Azure built-in roles](https://learn.microsoft.com/en-us/azure/role-based-access-control/built-in-roles)).

  Owner includes the account-key `listkeys` action, so before you cleared key access the portal could use the key for you ([Choose how to authorize access to blob data](https://learn.microsoft.com/en-us/azure/storage/blobs/authorize-data-operations-portal)). With key access off, the data role is the only way in.

  A role assignment has three parts: a security principal, a role definition and a scope ([What is Azure role-based access control (Azure RBAC)?](https://learn.microsoft.com/en-us/azure/role-based-access-control/overview)). Here the principal is you, the role is Storage Blob Data Contributor, and the scope is this storage account.

---

## 2b. Key Vault

- [ ] 11. Create the key vault

  ![Create a key vault, Basics tab: resource group LAB-LabUser001, name kv-labuser001-bmm1979 with a green check, region Central US, pricing tier Standard (A, B, C), soft delete enabled, 90 days, purge protection disabled](images/22-kv-basics.png)

  1. In the search box at the top of the portal, type `Key vaults`, then select **Key vaults** under **Services**.
  2. Select **Create**. The **Create a key vault** wizard opens on the **Basics** tab.
  3. Open **Resource group** and select `LAB-${LabUserXXX}`. Don't select **Create new**.
  4. Under **Instance details**, select **Key vault name** (A) and type `kv-labuser${NNN}-${suffix}`, with the placeholders replaced by your values.
  5. Open **Region** (B) and select `Central US`. This list shows `Central US` without the `(US)` prefix.
  6. Check that **Pricing tier** (C) is `Standard`.
  7. Leave **Recovery options** on its defaults. **Soft-delete** is fixed text, `Enabled`.
  8. Don't select **Review + create** yet. Select the **Access configuration** tab (step 12).

  ```text
  kv-labuser${NNN}-${suffix}
  ```

  Verify that the name field shows a green check and **Soft-delete** reads `Enabled`.

  A key vault stores tokens, passwords, certificates, API keys and other secrets, and controls tightly who can use them. Keeping secrets in a vault instead of in application code lowers the chance they leak ([About Azure Key Vault](https://learn.microsoft.com/en-us/azure/key-vault/general/overview)). LAB03 keeps the SQL admin password in this vault, and LAB04 keeps the SSH private key for the web VMs.

  The name is 3 to 24 characters, alphanumerics and hyphens, starts with a letter, ends with a letter or a number, has no consecutive hyphens, and is unique across Azure ([Naming rules and restrictions for Azure resources](https://learn.microsoft.com/en-us/azure/azure-resource-manager/management/resource-name-rules)). With the example values, `kv-labuser001-bmm1979` is 21 characters.

  Standard encrypts data with software libraries validated to FIPS 140 Level 1. Premium adds HSM-protected keys, which are keys held in a hardware security module. Nothing in these labs needs hardware-protected keys, so you stay on Standard ([About Azure Key Vault](https://learn.microsoft.com/en-us/azure/key-vault/general/overview)).

  Soft delete is on for every new vault and can't be disabled. A deleted vault is kept for a retention period of 7 to 90 days, 90 by default, which you can only set when you create the vault, and a soft-deleted vault keeps its name reserved until the retention ends. Purge protection is optional and off by default. With it on, a deleted vault or object can't be purged until the retention period passes, so a deleted vault would hold its name for up to 90 days. It stays off because nothing in these labs needs that protection ([Azure Key Vault soft-delete](https://learn.microsoft.com/en-us/azure/key-vault/general/soft-delete-overview)).

---

- [ ] 12. Choose the Azure RBAC permission model

  ![Access configuration tab with Azure role-based access control (recommended) selected and the three Resource access checkboxes unchecked](images/23-kv-access-configuration.png)

  1. Select the **Access configuration** tab.
  2. Check that **Azure role-based access control (recommended)** is selected under **Permission model**. Leave it.
  3. Leave the three **Resource access** checkboxes unchecked.
  4. Select the **Networking** tab (step 13).

  Verify that **Azure role-based access control (recommended)** is selected.

  The control plane and data plane from step 10 apply to a vault too. The control plane is where you manage the vault itself, such as creating or deleting it. The data plane is where you work with the keys, secrets and certificates inside it. The two are authorized independently. The control plane uses Azure RBAC. The data plane uses either a Key Vault access policy (the legacy model) or Azure RBAC, and the **Permission model** option on this tab picks one ([Provide access to Key Vault keys, certificates, and secrets with Azure RBAC](https://learn.microsoft.com/en-us/azure/key-vault/general/rbac-guide), [Secure your Azure Key Vault](https://learn.microsoft.com/en-us/azure/key-vault/general/secure-key-vault)).

  Azure RBAC manages permissions on keys, secrets and certificates in one place across all your key vaults. It works at management group, subscription, resource group or resource scope, and can give separate permissions on individual keys, secrets and certificates ([Provide access to Key Vault keys, certificates, and secrets with Azure RBAC](https://learn.microsoft.com/en-us/azure/key-vault/general/rbac-guide)). Starting with API version 2026-02-01, RBAC is also the default for new vaults, and access policies remain supported ([Plan for Azure RBAC as the default access control model](https://learn.microsoft.com/en-us/azure/key-vault/general/access-control-default)).

  With access policies, a user who has Contributor on the vault's control plane can give themselves data-plane access by setting an access policy, and RBAC removes that path. Switching a vault to RBAC also invalidates every access-policy permission, which can cause outages if equivalent roles aren't assigned, so you choose RBAC now, while the vault has no policies to lose ([Provide access to Key Vault keys, certificates, and secrets with Azure RBAC](https://learn.microsoft.com/en-us/azure/key-vault/general/rbac-guide)).

  ![Access configuration with Vault access policy selected, showing an access policy already created for LabUser001 with key, secret and certificate permissions](images/24-kv-access-policy-option.png)

  Selecting **Vault access policy** instead makes the portal pre-create an access policy for your lab user, with key, secret and certificate permissions. Select **Azure role-based access control** again if you opened this option to look.

  > **Would you like to know more?** [Provide access to Key Vault keys, certificates, and secrets with Azure role-based access control](https://learn.microsoft.com/en-us/azure/key-vault/general/rbac-guide)

---

- [ ] 13. Review the Networking tab and leave the defaults

  ![Key vault Networking tab with Enable public access checked and Allow access from All networks selected](images/25-kv-networking.png)

  1. Select the **Networking** tab.
  2. Change nothing on this tab. Leave **Private endpoint** empty and don't select **Create a private endpoint**.

  ![Key vault Networking tab with Selected networks chosen, showing the Virtual networks and Exception sections](images/26-kv-networking-selected.png)

  3. If you opened **Selected networks** to look, select **All networks** again.
  4. Select the **Tags** tab (step 14).

  Verify that **All networks** is selected.

  A vault can be reached publicly, through selected networks, or privately with Private Link, and you can also turn public access off and use private endpoints only ([Secure your Azure Key Vault](https://learn.microsoft.com/en-us/azure/key-vault/general/secure-key-vault)). This one stays open to all networks. The VMs in LAB03 and LAB04 read secrets from its public address, `kv-labuser${NNN}-${suffix}.vault.azure.net`. Reachable doesn't mean let in, and step 15 shows it: you're refused until you hold a data role. **Selected networks** would add a **Virtual networks** list, empty until you add a network, and an **Exception** that lets trusted Microsoft services bypass the firewall.

---

- [ ] 14. Add the tag and create the vault

  ![Key vault Tags tab with LabUser = LabUser001 entered](images/27-kv-tags.png)

  1. Select the **Tags** tab.
  2. In the first row, type `LabUser` in **Name** and your lab user name in **Value**, as you did in step 8. **Resource** shows `Key vault`.
  3. Select **Review + create**.

  ```text
  LabUser
  ```

  ```text
  ${LabUserXXX}
  ```

  ![Review + create: soft-delete Enabled, purge protection Disabled, permission model Azure role-based access control, the LabUser tag, and Create highlighted (A)](images/28-kv-review.png)

  4. On **Review + create**, check the summary before you create the vault.
  5. Select **Create** (A). Wait for the deployment to complete.

  Verify that **Permission model** reads `Azure role-based access control` and **Purge protection during retention period** reads `Disabled`.

---

- [ ] 15. See the RBAC denial

  ![The vault's Secrets page showing the warning The operation is not allowed by RBAC and the message You are unauthorized to view these contents](images/29-kv-secrets-denied.png)

  1. When the deployment is complete, select **Go to resource**. The key vault opens.
  2. In the left menu, expand **Objects** and select **Secrets**.
  3. Read the page. Don't try to create anything yet.

  Verify that the page shows **The operation is not allowed by RBAC** and **You are unauthorized to view these contents**. You're Owner on the resource group, and you still can't read secrets.

  This is the control plane and data plane split from step 10. Owner on the resource group covers the control plane, and reading or writing secrets is a data-plane operation that's authorized independently ([Secure your Azure Key Vault](https://learn.microsoft.com/en-us/azure/key-vault/general/secure-key-vault)). The vault uses the RBAC permission model, so you need a data role, and that's the next step.

---

- [ ] 16. Give yourself the Key Vault Secrets Officer role

  1. In the key vault's left menu, select **Access control (IAM)**.
  2. Select **Add** > **Add role assignment**. The **Add role assignment** page opens on the **Role** tab.

  ![Add role assignment, Role tab searching Key Vault Secrets Officer, listing four Key Vault roles with Key Vault Secrets Officer highlighted (A) and Next (B)](images/30-kv-role-select.png)

  3. On the **Role** tab, stay on **Job function roles**. In the search box, type the role name below.
  4. Select **Key Vault Secrets Officer** (A), then select **Next** (B).

  ```text
  Key Vault Secrets Officer
  ```

  5. On **Members**, select **Select members**, search for `${LabUserXXX}`, select your lab user in the results, and choose **Select**.
  6. Select **Review + assign**. The **Review + assign** tab opens.

  ![Review + assign: role Key Vault Secrets Officer, scope the key vault, member LabUser001, with Review + assign (A)](images/31-kv-role-review.png)

  7. Select **Review + assign** (A) again to create the assignment. Skip **Conditions**.

  Verify that the review page shows the role `Key Vault Secrets Officer`, the scope ending in `/vaults/kv-labuser${NNN}-${suffix}`, and your lab user as the member.

  Key Vault Secrets Officer can do any action on a vault's secrets except manage permissions, and it works only on vaults that use the Azure RBAC permission model. You need a role that can write, because you create a secret next and LAB03 and LAB04 add more. Key Vault Secrets User, the role the VMs get later, only reads secret contents ([Azure built-in roles](https://learn.microsoft.com/en-us/azure/role-based-access-control/built-in-roles)).

  You assigned the role on the vault itself. Microsoft recommends a vault per application per environment, with roles assigned at the vault scope and not on individual keys, secrets and certificates ([Provide access to Key Vault keys, certificates, and secrets with Azure RBAC](https://learn.microsoft.com/en-us/azure/key-vault/general/rbac-guide)).

---

- [ ] 17. Create a test secret

  1. Wait a few minutes after assigning the role. In the key vault's left menu, expand **Objects**, select **Secrets**, and reload the page (or select **Refresh**). The portal warns that recently changed role assignments can take several minutes to become effective.
  2. In the toolbar, select **Generate/Import**. The **Create a secret** page opens.

  ![Create a secret form: Upload options Manual, Name lab02-test-secret (A), Secret value masked (B), and Create (C)](images/32-kv-create-secret.png)

  3. In **Name** (A), type `lab02-test-secret`. In **Secret value** (B), type `hello-from-lab02`.
  4. Select **Create** (C).

  ```text
  lab02-test-secret
  ```

  ```text
  hello-from-lab02
  ```

  ![The Secrets page with the message that lab02-test-secret was successfully created and the secret listed as Enabled](images/33-kv-secret-created.png)

  Verify that the page says the secret `lab02-test-secret` was successfully created and lists it as **Enabled**.

  If you see **The operation is not allowed by RBAC** on the **Secrets** page after you assigned the role, the assignment hasn't taken effect yet. A new role assignment can take up to 10 minutes ([Troubleshoot Azure RBAC](https://learn.microsoft.com/en-us/azure/role-based-access-control/troubleshooting)). Reload the page every few minutes.

  A secret is a named value that the vault stores and hands out only to identities that hold a role on it. `lab02-test-secret` and `hello-from-lab02` are arbitrary. The secret only proves your role works, and nothing else uses it. Secret names are 1 to 127 characters, alphanumerics and hyphens ([Naming rules and restrictions for Azure resources](https://learn.microsoft.com/en-us/azure/azure-resource-manager/management/resource-name-rules)).

---

## 2c. Log Analytics workspace and diagnostics

- [ ] 18. Create the Log Analytics workspace

  1. In the search box at the top of the portal, type `Log Analytics workspaces`, then select **Log Analytics workspaces** under **Services**.
  2. Select **Create**. The **Create Log Analytics workspace** wizard opens on the **Basics** tab.

  ![Create Log Analytics workspace, Basics tab: resource group LAB-LabUser001 (A), name law-labuser001-bmm1979 with a green check (B), region Central US (C)](images/34-law-basics.png)

  3. Open **Resource group** (A) and select `LAB-${LabUserXXX}`. Don't select **Create new**.
  4. Under **Instance details**, select **Name** (B) and type `law-labuser${NNN}-${suffix}`, with the placeholders replaced by your values.
  5. Open **Region** (C) and select `Central US`.
  6. Select **Next : Tags >** at the bottom of the page.

  ```text
  law-labuser${NNN}-${suffix}
  ```

  ![Tags tab with LabUser = LabUser001 entered](images/35-law-tags.png)

  7. On **Tags**, type `LabUser` in **Name** and your lab user name in **Value**, then select **Review + Create**.

  ```text
  LabUser
  ```

  ```text
  ${LabUserXXX}
  ```

  ![Review + Create: validation passed, pricing tier Pay-as-you-go (Per GB 2018), tag LabUser = LabUser001, and Create highlighted (A)](images/36-law-review.png)

  8. On **Review + Create**, check the summary, then select **Create** (A) and wait for the deployment to complete.

  Verify that the page shows **Validation passed**, **Pricing tier** `Pay-as-you-go (Per GB 2018)` and your tag.

  A Log Analytics workspace is a data store that collects log data from Azure and non-Azure resources and applications. Alerts, insights and queries all read from it, and LAB05 queries it ([Log Analytics workspace overview](https://learn.microsoft.com/en-us/azure/azure-monitor/logs/log-analytics-workspace-overview)).

  The name is 4 to 63 characters, alphanumerics and hyphens, starting and ending with an alphanumeric ([Naming rules and restrictions for Azure resources](https://learn.microsoft.com/en-us/azure/azure-resource-manager/management/resource-name-rules)), and it has to be unique per resource group ([Create a Log Analytics workspace](https://learn.microsoft.com/en-us/azure/azure-monitor/logs/quick-create-workspace)). With the example values, `law-labuser001-bmm1979` is 22 characters.

  Creating or keeping a workspace costs nothing. You pay for the data you ingest and for retention, based on each table's plan ([Log Analytics workspace overview](https://learn.microsoft.com/en-us/azure/azure-monitor/logs/log-analytics-workspace-overview)). The default tier is pay-as-you-go, the `Pay-as-you-go (Per GB 2018)` on the review page, and each workspace is billed separately. Analytics Logs include 31 days of retention at no extra cost ([Azure Monitor Logs cost calculations and options](https://learn.microsoft.com/en-us/azure/azure-monitor/logs/cost-logs)). Nothing is charged until data collection starts ([Create a Log Analytics workspace](https://learn.microsoft.com/en-us/azure/azure-monitor/logs/quick-create-workspace)), and steps 19 to 21 start it.

  > **Would you like to know more?** [Azure Monitor Logs cost calculations and options](https://learn.microsoft.com/en-us/azure/azure-monitor/logs/cost-logs)

---

- [ ] 19. Send the NSG logs to the workspace

  A diagnostic setting sends a resource's logs and metrics to a destination you choose, here your workspace. Resource logs record the operations a resource performed, and Azure collects none of them until you create a setting. Platform metrics are numbers Azure measures on the resource, and it collects those on its own ([Diagnostic settings in Azure Monitor](https://learn.microsoft.com/en-us/azure/azure-monitor/data-collection/diagnostic-settings), [Monitor Azure Virtual Network](https://learn.microsoft.com/en-us/azure/virtual-network/monitor-virtual-network)). Each setting covers one resource, so the two NSGs need two.

  - [ ] 19a. `frontend-nsg`

    ![The frontend-nsg Diagnostic settings page with no settings defined, Add diagnostic setting (A) and the two NSG log categories listed](images/37-nsg-diagnostics-empty.png)

    1. In the search box at the top of the portal, type `Resource groups`, then select **Resource groups** under **Services**.
    2. Select `LAB-${LabUserXXX}`, then select `frontend-nsg` in the resource list.
    3. In the left menu, expand **Monitoring** and select **Diagnostic settings**. The page says **No diagnostic settings defined**.
    4. Select **Add diagnostic setting** (A).

    ![The Diagnostic setting form: name send-to-law (A), allLogs checked (B), the two categories greyed out and checked, and Send to Log Analytics workspace selected with law-labuser001-bmm1979 (C)](images/38-diag-setting-nsg.png)

    5. In **Diagnostic setting name** (A), type `send-to-law`.
    6. Under **Logs** > **Category groups**, check **allLogs** (B). It selects both categories, **Network Security Group Event** and **Network Security Group Rule Counter**, and greys them out.
    7. Under **Destination details**, check **Send to Log Analytics workspace**, then open **Log Analytics workspace** (C) and select `law-labuser${NNN}-${suffix} ( centralus )`.
    8. Select **Save** in the toolbar above the form. The page returns to the **Diagnostic settings** list.

    ```text
    send-to-law
    ```

    ![The frontend-nsg Diagnostic settings page listing send-to-law with the workspace law-labuser001-bmm1979](images/39-nsg-diagnostics-saved.png)

    Verify that the list shows `send-to-law` with `law-labuser${NNN}-${suffix}` as the **Log Analytics workspace**.

  - [ ] 19b. `database-nsg`

    Repeat 19a on `database-nsg`. It has the same two categories, and you use the same setting name and the same workspace.

    1. Open the `LAB-${LabUserXXX}` resource group and select `database-nsg`.
    2. In the left menu, expand **Monitoring**, select **Diagnostic settings**, and select **Add diagnostic setting**.
    3. In **Diagnostic setting name**, type `send-to-law`.
    4. Check **allLogs** under **Category groups**.
    5. Check **Send to Log Analytics workspace** and select `law-labuser${NNN}-${suffix} ( centralus )`.
    6. Select **Save**.

    Verify that `database-nsg` lists `send-to-law` with `law-labuser${NNN}-${suffix}`.

  An NSG has two log categories. **Network Security Group Event** records the NSG rules applied to VMs, and **Network Security Group Rule Counter** counts how many times each rule allowed or denied traffic ([Resource logging for a network security group](https://learn.microsoft.com/en-us/azure/virtual-network/virtual-network-nsg-manage-log)). **allLogs** is a category group that selects every category, which is why both boxes are greyed out and checked. No VM is in either subnet yet, so the event log has nothing to record until LAB03 and LAB04.

  A setting can send to a Log Analytics workspace, a storage account, an event hub or a partner solution. You choose the workspace because LAB05 queries it. Diagnostic settings are billed by destination and volume, so Microsoft advises collecting only the categories you need, and an NSG has only these two ([Diagnostic settings in Azure Monitor](https://learn.microsoft.com/en-us/azure/azure-monitor/data-collection/diagnostic-settings)).

  After you create a setting, data should start arriving within 90 minutes, and the workspace creates its table when the first records arrive ([Diagnostic settings in Azure Monitor](https://learn.microsoft.com/en-us/azure/azure-monitor/data-collection/diagnostic-settings)). Until then there's nothing to query.

---

- [ ] 20. Send the VNet logs and metrics to the workspace

  1. In the search box at the top of the portal, type `Resource groups`, select **Resource groups** under **Services**, select `LAB-${LabUserXXX}`, then select `labuser${NNN}-vnet` in the resource list.
  2. In the left menu, expand **Monitoring** and select **Diagnostic settings**.
  3. Select **Add diagnostic setting**. The **Diagnostic setting** form opens.

  ![The Diagnostic setting form for labuser001-vnet: name send-to-law (A), allLogs checked (B), AllMetrics checked (C), and Send to Log Analytics workspace with law-labuser001-bmm1979 (D)](images/40-diag-setting-vnet.png)

  4. In **Diagnostic setting name** (A), type `send-to-law`.
  5. Under **Logs** > **Category groups**, check **allLogs** (B). The category `VM protection alerts` turns greyed out and checked.
  6. Under **Metrics**, check **AllMetrics** (C).
  7. Under **Destination details**, check **Send to Log Analytics workspace** and select `law-labuser${NNN}-${suffix} ( centralus )` (D).
  8. Select **Save**.

  ```text
  send-to-law
  ```

  Verify that the list shows `send-to-law` for `labuser${NNN}-vnet`.

  A virtual network has one log category, **VM protection alerts**, so **allLogs** selects only that one ([Supported logs for Microsoft.Network/virtualNetworks](https://learn.microsoft.com/en-us/azure/azure-monitor/reference/supported-logs/microsoft-network-virtualnetworks-logs)). Azure collects platform metrics on its own and shows them in metrics explorer. **AllMetrics** also routes them to the workspace, so you can query them next to the logs ([Monitor Azure Virtual Network](https://learn.microsoft.com/en-us/azure/virtual-network/monitor-virtual-network)).

---

- [ ] 21. Send the storage account logs and metrics to the workspace

  1. In the search box at the top of the portal, type `Resource groups`, select **Resource groups** under **Services**, select `LAB-${LabUserXXX}`, then select `stlabuser${NNN}${suffix}` in the resource list.
  2. In the left menu, expand **Monitoring** and select **Diagnostic settings**.

  ![The storage account Diagnostic settings page listing the account and its blob, queue, table and file services, all Disabled, with the blob row highlighted (A)](images/41-storage-diagnostics-services.png)

  3. Select the `blob` row (A), then select **Add diagnostic setting**. The **Diagnostic setting** form opens. Ignore the purple banner above the name field, which is about a preview way to collect metrics.

  ![The blob Diagnostic setting form: name send-to-law (A), allLogs checked (B), Transaction checked under Metrics (C), and the workspace destination (D)](images/42-diag-setting-storage-blob.png)

  4. In **Diagnostic setting name** (A), type `send-to-law`.
  5. Under **Logs** > **Category groups**, leave **audit** unchecked and check **allLogs** (B). The categories **Storage Read**, **Storage Write** and **Storage Delete** turn greyed out and checked.
  6. Under **Metrics**, check **Transaction** (C).
  7. Under **Destination details**, check **Send to Log Analytics workspace** and select `law-labuser${NNN}-${suffix} ( centralus )` (D).
  8. Select **Save**.

  ```text
  send-to-law
  ```

  Verify that the `blob` row now shows a diagnostics status other than **Disabled**.

  The storage account has a diagnostic setting for the account and one for each service in it: `blob`, `queue`, `table` and `file`. They're all `Disabled` until you add one. You set up `blob` because the scripts are blobs. **allLogs** selects **Storage Read**, **Storage Write** and **Storage Delete**, so every read, upload and delete of a blob is logged. **Transaction** counts the requests made to the service, successful or not ([Supported metrics for Microsoft.Storage/storageAccounts/blobServices](https://learn.microsoft.com/en-us/azure/azure-monitor/reference/supported-metrics/microsoft-storage-storageaccounts-blobservices-metrics)).

  To see data arrive, open the `scripts` container again so the portal lists its blobs, then wait up to 90 minutes. Open `law-labuser${NNN}-${suffix}` > **Logs**, replace the text in the editor with this query, and select **Run**:

  ```kql
  StorageBlobLogs
  | where TimeGenerated > ago(1d) and OperationName == 'ListBlobs'
  | project TimeGenerated, OperationName, AuthenticationType, StatusText
  | order by TimeGenerated desc
  ```

  Verify that a `ListBlobs` row appears with `AuthenticationType` `OAuth` and `StatusText` `Success`. The portal listed the blobs with your Entra sign-in, which is the only way in now that key access is off.

---

## Check your work

`LAB-${LabUserXXX}` now also has the storage account `stlabuser${NNN}${suffix}`, the key vault `kv-labuser${NNN}-${suffix}` and the workspace `law-labuser${NNN}-${suffix}`. It holds an Event Grid system topic named after the storage account as well. Your subscription has Defender for Storage turned on, and malware scanning adds that topic to the account's resource group ([Introduction to malware scanning](https://learn.microsoft.com/en-us/azure/defender-for-cloud/introduction-malware-scanning)).

[Lab guides](../LabGuides.md) | [Previous: LAB01 - Create Virtual Networking](../LAB01/lab01.md) | [Next: LAB03 - SQL Server on a Windows VM](../LAB03/lab03.md)

<!--
PROMPT (owner, kept verbatim):

> PROMPT: Lab02 is going to create some dependencies for this and other labss..
>
> 2a. Create New Storage account that will be used to store CloudInit Script (bash)...  Create container and configure required permissions for blob.
> - Make sure LabUser has required permissions (RBAC ONLY!)
> - Explain the purpose of Storage Accounts in Azure Ecosystem with supporting (Would you like to know more: Link to MSLEARN)
> - Cover different Resilency Options.. LRS,GRS, ZRS, GZRS, RA-GRS
>
> 2b. Create Keyvault for storing secrets and VM SSH Keys
> - Make sure LabUser has required permissions (RBAC ONLY!)
> - Explain the purpose of Keyvaults and the options for Dataplane access and why we are moving toward RBAC | (Would you like to know more: Link to MSLEARN)
>
> 2c. Create Log Analytics Workspace for diagnostics and Observability we'll setup in the 4th Lab. Right now just walk through creating Log Analytics workspace.
> - Then walk the student through how to update NSG, VNET, and Storage account to send logging/metrics data to it.
> - Explain the reason, costs, and delays we use Log Analytics Workspaces. (Would you like to know more: Link to MSLEARN)
>
> Once these are built and configured - that will wrap up LAB02: Storage Account, Secrets Management, and Log Collection
-->
