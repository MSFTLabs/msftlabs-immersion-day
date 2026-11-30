[Lab guides](../LabGuides.md) | [Previous: LAB02 - Storage Account, Secrets Management, and Log Collection](../LAB02/lab02.md) | [Next: LAB04 - Web tier: load balancer and two Ubuntu VMs](../LAB04/lab04.md)

# LAB03 - SQL Server on a Windows VM

You build one SQL Server VM in the `database` subnet and load the eShopOnWeb sample databases into it. The web servers in LAB04 read their data from it.

The VM has no public IP. `database-nsg` from LAB01 lets the `frontend` subnet reach it on port 1433, the SQL Server port, and lets the Bastion subnet reach it on port 3389, the RDP port, so you open its desktop through Bastion. The VM gets a managed identity (an identity in Microsoft Entra ID that belongs to the VM), and you give that identity read access to your key vault and storage account. A script that you run on the VM uses the identity to read the SQL password from Key Vault and the load file from Blob Storage, so no password or key is saved on the VM. Then you turn on Microsoft Entra authentication so your lab user can sign in to SQL Server with its own account, and you send the VM's performance data to your Log Analytics workspace.

## Before you start

Replace these placeholders with your own values wherever they appear:

| Placeholder     | Meaning                                      | Example value |
| --------------- | -------------------------------------------- | ------------- |
| `${LabUserXXX}` | your lab user name, with the capital letters | `LabUser001`  |
| `${NNN}`        | the three-digit number of your lab user      | `001`         |
| `${suffix}`     | your initials plus birth year, lower case    | `bmm1979`     |

- [ ] Signed in to `https://portal.azure.com` as your lab user, `${LabUserXXX}@msftlabs.org`.
- [ ] LAB01 and LAB02 are complete. You need `labuser${NNN}-vnet` with the `database` subnet (private subnet **cleared**, no delegation), `database-nsg` with its `Allow-Frontend-to-SQL` (1433) and `Allow-Bastion-RDP` (3389) rules, Bastion, the storage account with the `scripts` container, the key vault, and `law-labuser${NNN}-${suffix}`.
- [ ] You know your suffix from LAB02. Use the same suffix in every lab. The VM name `sql${NNN}${suffix}` can't be longer than 15 characters, and `sql` plus the three digits already use 6, so the suffix is 9 characters or fewer.
- [ ] The subscription has the `Microsoft.SqlVirtualMachine` resource provider registered. A subscription has to be registered for a resource provider before you can use it ([Azure resource providers and types](https://learn.microsoft.com/en-us/azure/azure-resource-manager/management/resource-providers-and-types)). If it isn't, the VM deployment finishes with the error `MissingSubscriptionRegistration` for `Microsoft.SqlVirtualMachine/sqlVirtualMachines`. Your instructor registers it once for the subscription.
- [ ] You have the two files in `C:\labs\LAB03\assets` on your lab desktop: [eshop-init.sql](assets/eshop-init.sql) and [Load-eShopData.ps1](assets/Load-eShopData.ps1). You upload them in step 14 and don't edit either one.

---

## 3a. Create the SQL Server VM

- [ ] 1. Pick the image

  1. In the search box at the top of the portal, type `SQL virtual machines`, then select **SQL virtual machines** under **Services**.
  2. Select **Create**. The **SQL Server on Azure Virtual Machines** page opens.
  3. Open the **Select an image offer** list (A in the first image below). The group **SQL Server 2025 on Windows Server 2025** is at the top.
  4. In that group, select `Free SQL Server License: SQL Server 2025 Enterprise Developer on Windows Server 2025` (A in the first image).
  5. Select **Create SQL Virtual Machine** (B in the second image).

  ![The SQL Server on Azure Virtual Machines page with the Select an image offer list open, SQL Server 2025 on Windows Server 2025 at the top (A)](images/04-sqlvm-offers-list.png)

  ![The SQL Server on Azure Virtual Machines page with the SQL Server 2025 Enterprise Developer on Windows Server 2025 offer selected (A) and Create SQL Virtual Machine (B)](images/05-sqlvm-offer-selected.png)

  Verify that the **Create a virtual machine** wizard opens with that image.

  SQL Server on Azure Virtual Machines is a full version of SQL Server on a VM that you create like any other VM. That's why it goes in your own subnet behind your own NSG, and why you can open its desktop. The `Enterprise Developer` edition is free for development and testing but not for production, so you pay for the VM and nothing extra for SQL Server.

  Microsoft Entra authentication needs SQL Server 2022 or later, so an older image from the list couldn't do step 13 ([Enable Microsoft Entra authentication for SQL Server on Azure VMs](https://learn.microsoft.com/en-us/azure/azure-sql/virtual-machines/windows/configure-azure-ad-authentication-for-sql-vm)).

  > **Would you like to know more?** [Provision SQL Server on Azure VM (Azure portal)](https://learn.microsoft.com/en-us/azure/azure-sql/virtual-machines/windows/create-sql-vm-portal)

---

- [ ] 2. Basics

  1. Open the **Resource group** list (A) and select `LAB-${LabUserXXX}`, your existing group. Don't select **Create new**.
  2. In **Virtual machine name** (B), type the name below with your own values in place of the placeholders.
  3. Open **Region** (C) and select `(US) Central US`.
  4. Check that **Image** (D) shows the image from step 1.

  ![Basics tab: resource group LAB-LabUser001 (A), name sql001bmm1979 (B), region Central US (C), image SQL Server 2025 Enterprise Developer (D)](images/06-vm-basics-top.png)

  ```text
  sql${NNN}${suffix}
  ```

  5. Scroll down to **Size** (A in the first image below) and select **See all sizes**, even if the portal already shows `Standard_D2s_v5 - 2 vcpus, 8 GiB memory`. Picking the size from the list means you chose it rather than took a default.
  6. In the search box of the **Select a VM size** page (A in the size picker image), type `D2s_v5`. The page reads **Showing 1 VM sizes**.
  7. Expand the **D-Series v5** group, select the `D2s_v5` row, and select **Select** at the bottom of the page.
  8. Back on **Basics**, under **Administrator account**, type the username below in **Username** (B), then the password below in **Password** and **Confirm password** (C).

  ![Basics tab scrolled down: size Standard_D2s_v5 (A), username labAdmin (B), password and confirm password (C)](images/07-vm-basics-size-admin.png)

  ![Select a VM size with D2s_v5 typed in the search box (A) and one D-Series v5 group listed](images/09-vm-size-picker.png)

  ```text
  labAdmin
  ```

  ```text
  P@55word2026!
  ```

  9. Under **Public inbound ports** (A in the image below), select `None`.

  ![Basics tab, bottom: Public inbound ports set to None (A), Use an existing Windows Server license unchecked](images/08-vm-basics-ports.png)

  Verify that **Public inbound ports** is `None` and that the name field has no red error.

  `labAdmin` is the local Windows administrator account. You sign in with it through Bastion in step 15. It's separate from the SQL login you create in step 7, which exists only inside SQL Server.

  `D2s_v5` has 2 vCPUs and 8 GiB of memory, which is more than the sample databases need. `None` for **Public inbound ports** keeps RDP closed to the internet. The VM also gets no public IP in step 4, so Bastion is the only way to its desktop.

  Windows VM names are 1 to 15 characters and can't contain periods or end with a hyphen ([Naming rules and restrictions for Azure resources](https://learn.microsoft.com/en-us/azure/azure-resource-manager/management/resource-name-rules)). The deployment uses the same value as the Windows computer name.

---

- [ ] 3. Disks

  1. Select **Next** until the **Disks** tab is open, or select the **Disks** tab.
  2. Leave **OS disk type** (A) on `Premium SSD`. Change nothing else.

  ![Disks tab: Encryption at host checked, OS disk size Image default (127 GiB), OS disk type Premium SSD (A), Delete with VM checked, Key management Platform-managed key](images/10-vm-disks.png)

  Verify that **OS disk type** reads `Premium SSD`.

  This is the disk Windows boots from. The disks that hold the SQL Server data, log and tempdb files are separate disks that you size on the **SQL Server settings** tab (step 7), not here.

---

- [ ] 4. Networking

  1. Select **Next** to open the **Networking** tab.
  2. Open **Virtual network** (A) and select `labuser${NNN}-vnet`.
  3. Open **Subnet** (B) and select `database - 10.0.2.0/24`, so the VM falls under `database-nsg` from LAB01.
  4. Open **Public IP** (C) and select `None`.
  5. Under **NIC network security group** (D), select `None`.

  ![Networking tab: virtual network labuser001-vnet (A), subnet database - 10.0.2.0/24 (B), Public IP None (C), NIC network security group None (D), with the portal note that database-nsg is already associated to the subnet](images/11-vm-networking.png)

  Verify that the portal says the `database` subnet is already associated with `database-nsg`.

  If **Subnet** shows the default `snet-centralus-4 - 10.0.3.0/24`, open the list and select `database - 10.0.2.0/24` instead.

  `database-nsg` already filters everything that enters the `database` subnet, from the 1433 rule for `frontend` to the 3389 rule for Bastion. You can attach a second NSG to the VM's network interface, but then traffic has to pass both ([Network security groups and application security groups](https://learn.microsoft.com/en-us/azure/networking/design-guide/network-application-security-groups)). This VM uses the subnet NSG alone, so there's one place to look when a connection is blocked.

  With **Public IP** on `None`, nothing on the internet can address the VM. Bastion reaches it by its private IP address ([What is Azure Bastion?](https://learn.microsoft.com/en-us/azure/bastion/bastion-overview)).

  You cleared **Private subnet** on `database` in LAB01, so a VM here gets a default outbound public IP. VMs in a private subnet can't rely on it ([Default outbound access in Azure](https://learn.microsoft.com/en-us/azure/virtual-network/ip-services/default-outbound-access)). SQL Server needs outbound access to Microsoft Entra ID and the Microsoft Graph endpoint for Microsoft Entra authentication, and the default VM configuration allows it ([Enable Microsoft Entra authentication for SQL Server on Azure VMs](https://learn.microsoft.com/en-us/azure/azure-sql/virtual-machines/windows/configure-azure-ad-authentication-for-sql-vm)). A private subnet would block that until you add an explicit outbound method.

---

- [ ] 5. Management: system-assigned managed identity

  1. Select **Next** to open the **Management** tab.
  2. Check **Enable system assigned managed identity** (A).

  ![Management tab: Enable system assigned managed identity checked (A); Login with Microsoft Entra ID, auto-shutdown, Disaster Recovery, periodic assessment and hibernation unchecked](images/12-vm-management.png)

  Verify that **Enable system assigned managed identity** is checked.

  A system-assigned identity is a service principal that Azure creates in Microsoft Entra ID for the VM when you enable it. It shares the VM's life cycle, so deleting the VM deletes the identity ([How managed identities for Azure resources work with Azure virtual machines](https://learn.microsoft.com/en-us/entra/identity/managed-identities-azure-resources/how-managed-identities-work-vm)). Code on the VM asks the Instance Metadata Service for a token and presents it to Key Vault and Storage, so no password or key is stored on the VM ([How to use managed identities for Azure resources on an Azure VM to acquire an access token](https://learn.microsoft.com/en-us/entra/identity/managed-identities-azure-resources/how-to-use-vm-token)). You give the identity its access in step 11, and SQL Server uses it to talk to Microsoft Entra ID in step 13. Leave **Login with Microsoft Entra ID** unchecked: it lets people sign in to Windows with Entra credentials, which is a different setting from step 13.

---

- [ ] 6. Monitoring and Advanced

  1. Select **Next** to open the **Monitoring** tab. Change nothing, including **Boot diagnostics** (A).

  ![Monitoring tab: Enable recommended alert rules unchecked, Boot diagnostics set to Enable with managed storage account (A), OS guest diagnostics and application health monitoring unchecked](images/13-vm-monitoring.png)

  2. Select **Next** to open the **Advanced** tab. Change nothing.

  ![Advanced tab: no extensions or VM applications selected and Custom data empty (A)](images/14-vm-advanced.png)

  Verify that **Custom data** (A) is empty. The SQL IaaS Agent extension comes from the SQL Server settings, not from this tab.

  Boot diagnostics is on by default with a storage account that Azure manages, which is why it adds nothing to your resource group. Nothing on these tabs sends data to your workspace. You connect the VM to `law-labuser${NNN}-${suffix}` after it exists (step 19).

---

- [ ] 7. SQL Server settings

  1. Select **Next** to open the **SQL Server settings** tab.
  2. Under **Security & Networking**, open **Network endpoint type** (A) and select `Private (within virtual network)`. The instance is then reachable from inside the virtual network, including the `frontend` subnet and sessions on the VM itself, and not from the internet.
  3. Check that **Port** (B) is `1433`.
  4. Under **Storage configuration**, select **Change configuration** (C). The **Configure storage** pane opens.

  ![SQL Server settings tab: network endpoint type Private (A), port 1433 (B), Enable SQL Authentication unchecked, Azure Key Vault Integration unchecked, storage showing three 1024 GiB Premium SSD volumes with Change configuration (C)](images/15-sql-settings-top.png)

  The pane defaults to 1024 GiB for each volume. The lab database is tens of megabytes, so change all three to 128 GiB:

  5. In **Data storage**, open the size list in the disk row (A in the first image below) and select the 128 GiB size. Leave the system databases checkbox (B) unchecked.
  6. Scroll down to **Log storage**, open the size list (A in the second image) and select the 128 GiB size.
  7. In **tempdb storage**, open the size list (B in the second image) and select the 128 GiB size.
  8. Select **Ok** (C in the second image).

  ![Configure storage pane, Data storage section: data drive F:\data, disk size 1024 GiB Premium SSD (A), and the system databases checkbox (B)](images/16-sql-storage-data.png)

  ![Configure storage pane scrolled down: Log storage disk 128 GiB Premium SSD (A), tempdb storage disk 128 GiB Premium SSD (B), Ok (C)](images/17-sql-storage-log-tempdb.png)

  Verify that the **Storage** summary on the tab now lists 128 GiB for data, log and tempdb.

  Back on the tab, set the logins:

  9. Check **Enable SQL Authentication** (A in the image below).
  10. In **Login name** (B), type the SQL login name below.
  11. In **Password** (C), type the password below.

  ![SQL Server settings after your changes: Enable SQL Authentication checked (A), login name sqlAdmin (B), password (C), and the storage summary with 128 GiB volumes (D)](images/18-sql-settings-auth.png)

  ```text
  sqlAdmin
  ```

  ```text
  P@55word2026!
  ```

  Verify that the **Storage** summary (D) lists three 128 GiB volumes and that **Enable SQL Authentication** (A) is checked.

  Port 1433 is the port SQL Server listens on by default, and it's the port `database-nsg` allows from `frontend`. **Private (within virtual network)** allows connections from machines and services in the same virtual network ([Provision SQL Server on Azure VM (Azure portal)](https://learn.microsoft.com/en-us/azure/azure-sql/virtual-machines/windows/create-sql-vm-portal)).

  The data disk holds the database files. The log disk holds the transaction logs. The tempdb disk holds `tempdb`, the scratch database SQL Server recreates every time it starts. The system databases checkbox would move the system databases off `C:` onto the data drive, and you leave it off.

  Windows authentication already works, using the local administrator account. The SQL login you create here is a second way in. The load script in step 16 uses it, so does step 17, and so do the web servers in LAB04. The portal makes this login a member of the `sysadmin` role, which has full control of the instance, and that's why step 17 can use it to create more logins. Microsoft Entra authentication from step 13 lets you sign in with your lab user as well.

  Leave **Enable Azure Key Vault Integration** unchecked. It's a different feature, for Key Vault to hold the cryptographic keys SQL Server uses, and it asks for a key vault URL and a service principal. Your VM reads a secret from Key Vault through its managed identity instead (steps 10 and 11).

---

- [ ] 8. Tags, review, create

  1. Select **Next** to open the **Tags** tab.
  2. In the first row, select the **Name** box and type the tag name below. If `LabUser` appears in a suggestion list, select it.
  3. In the **Value** box on the same row, type your lab user name, `${LabUserXXX}`, or select it from the suggestion list.
  4. Leave **Resource** on `All resources selected` (A).

  ![Tags tab: name LabUser, value LabUser001, applied to all resources (A)](images/19-vm-tags.png)

  ```text
  LabUser
  ```

  ```text
  ${LabUserXXX}
  ```

  5. Select **Next** (or the **Review + create** tab).
  6. Check **Price** (A in the image below), which reads `1 X Standard D2s_v5` with the hourly price. Under **Basics**, check **Resource group** `LAB-${LabUserXXX}`, **Virtual machine name** `sql${NNN}${suffix}`, **Region** `Central US`, **Size** `Standard D2s_v5` and **Username** `labAdmin`.
  7. Select **Create** (B). The deployment takes several minutes.

  ![Review + create: the price summary (A) and the Create button (B)](images/20-vm-review.png)

  Verify that the deployment finishes with **Your deployment is complete**.

  If you see the error `MissingSubscriptionRegistration`, stop and tell your instructor (see **Before you start**).

  The tag applies to the VM, the NIC and the disks because **Resource** says `All resources selected`. Tags don't pass down from the resource group (LAB02, step 8).

---

- [ ] 9. Check the SQL virtual machine resource

  1. In the search box at the top of the portal, type `SQL virtual machines`, then select **SQL virtual machines** under **Services**.
  2. Select `sql${NNN}${suffix}` in the list. The **Overview** page opens.
  3. In **Essentials**, check that **Status** is `Online` and **Location** is `Central US`.
  4. Check that **Version** is `SQL2025` and **Edition** is `Developer` (A), that **Tags** shows `LabUser : ${LabUserXXX}` (B), and that **Extension health status** is `Healthy` (C).
  5. Check that **Virtual machine OS** is `Windows (Windows Server 2025 Datacenter)`, **Virtual machine size** is `Standard D2s v5` and **License type** is `Pay As You Go`.

  ![The sql001bmm1979 SQL virtual machine overview: version SQL2025 and edition Developer (A), the LabUser tag (B), extension health status Healthy (C)](images/21-sqlvm-overview.png)

  Verify that **Extension health status** is `Healthy`, because the **Security Configuration** blade you use in step 13 depends on the extension.

  Your resource group now has a virtual machine and a SQL virtual machine with the same name. The second one is the SQL IaaS Agent extension's resource, and Microsoft Entra authentication on the VM requires the extension ([Automate management with the Windows SQL Server IaaS Agent extension](https://learn.microsoft.com/en-us/azure/azure-sql/virtual-machines/windows/sql-server-iaas-agent-extension-automate-management)). **License type** reads `Pay As You Go` on this page, but the Developer edition has no SQL Server license charge, so the VM is the only thing you pay for.

---

## 3b. Let the VM identity read Key Vault and Storage

- [ ] 10. Store the SQL password in Key Vault

  1. In the search box at the top of the portal, type `Key vaults`, then select **Key vaults** under **Services**.
  2. Select your key vault, `kv-labuser${NNN}-${suffix}`.
  3. In the left menu, expand **Objects** and select **Secrets**.
  4. Select **Generate/Import**. The **Create a secret** page opens. You created `lab02-test-secret` the same way in LAB02.
  5. In **Name** (A), type the secret name below.
  6. In **Secret value** (B), type the SQL password below. It's the password you gave `sqlAdmin` in step 7.
  7. Select **Create** (C).

  ![Create a secret form: name sqladmin-password (A), secret value (B) and Create (C)](images/22-kv-create-sqlsecret.png)

  ```text
  sqladmin-password
  ```

  ```text
  P@55word2026!
  ```

  Verify that the **Secrets** list shows `sqladmin-password` with the status **Enabled**.

  The password is in Key Vault so that nothing you paste on the VM or save in a file contains it. The load script in step 16 reads it from here when it runs, and the web servers in LAB04 read their database connection strings from the same vault.

---

- [ ] 11. Give the VM identity read access

  - [ ] 11a. Key Vault Secrets User on the key vault

    1. In the search box at the top of the portal, type `Key vaults`, select **Key vaults** under **Services**, and select `kv-labuser${NNN}-${suffix}`.
    2. In the left menu, select **Access control (IAM)**.
    3. Select **Add**, then select **Add role assignment**. The **Add role assignment** page opens on the **Role** tab.
    4. On the **Role** tab, select the role `Key Vault Secrets User`, then select **Next**. The **Members** tab opens.
    5. Under **Assign access to** (A), select `Managed identity`.
    6. Next to **Members**, select **Select members**. In the pane that opens, set **Managed identity** to `Virtual machine` (the portal adds a count in brackets after the name), select `sql${NNN}${suffix}`, and select **Select**.
    7. Check that the **Members** table lists `sql${NNN}${suffix}` with the type **Virtual machine** (B).
    8. Select **Review + assign** (C). The **Review + assign** tab opens.
    9. Check that the review page shows the role `Key Vault Secrets User`, the scope `/vaults/kv-labuser${NNN}-${suffix}` and the member `sql${NNN}${suffix}`, then select **Review + assign** (C in the second image) again.

    ![Add role assignment, Members tab: Selected role Key Vault Secrets User, Assign access to Managed identity (A), member sql001bmm1979 of type Virtual machine (B), Review + assign (C)](images/23-kv-role-members-mi.png)

    ![Review + assign: role Key Vault Secrets User (A), scope the key vault, member sql001bmm1979 (B), Review + assign (C)](images/24-kv-role-review-mi.png)

    ```text
    Key Vault Secrets User
    ```

    Verify that **Access control (IAM)** > **Role assignments** on the key vault lists `Key Vault Secrets User` for `sql${NNN}${suffix}`.

  - [ ] 11b. Storage Blob Data Reader on the storage account

    1. In the search box at the top of the portal, type `Storage accounts`, select **Storage accounts** under **Services**, and select `stlabuser${NNN}${suffix}`.
    2. In the left menu, select **Access control (IAM)**.
    3. Select **Add**, then select **Add role assignment**.
    4. On the **Role** tab, select the role `Storage Blob Data Reader`, then select **Next**.
    5. On the **Members** tab, set **Assign access to** to `Managed identity`, select **Select members**, set **Managed identity** to `Virtual machine`, select `sql${NNN}${suffix}`, and select **Select**.
    6. Select **Review + assign**, check that the role is `Storage Blob Data Reader`, the scope is your storage account and the member is `sql${NNN}${suffix}`, and select **Review + assign** again. The screens look like the two images in 11a.

    ```text
    Storage Blob Data Reader
    ```

    Verify that **Access control (IAM)** > **Role assignments** on the storage account lists `Storage Blob Data Reader` for `sql${NNN}${suffix}` and your own `Storage Blob Data Contributor` from LAB02.

  The VM identity can't read anything until you give it a role, the same way you gave yourself roles in LAB02: a principal (here the VM), a role and a scope. Key Vault Secrets User reads secret contents, and it works only on vaults that use the Azure RBAC permission model, which is how you built yours in LAB02 ([Provide access to Key Vault keys, certificates, and secrets with Azure role-based access control](https://learn.microsoft.com/en-us/azure/key-vault/general/rbac-guide)). Storage Blob Data Reader reads and lists containers and blobs ([Azure built-in roles](https://learn.microsoft.com/en-us/azure/role-based-access-control/built-in-roles)). Neither can write, and the VM doesn't need to. You assign each one on the single vault or storage account the script uses, so the VM has no access to anything else in the resource group.

---

## 3c. Microsoft Entra authentication

- [ ] 12. Grant Microsoft Graph permissions to the VM identity (instructor step)

  Your instructor runs this step for your VM, so you run nothing here. Give your instructor your VM name, `sql${NNN}${suffix}`, and wait until they confirm.

  When you create a Microsoft Entra login in SQL Server, and when someone connects with one, SQL Server uses the VM's managed identity to query Microsoft Graph, the API that exposes Microsoft Entra directory data. That's why the identity needs read permissions on users, groups and applications: either the Directory Readers role, or three Graph application permissions, `User.Read.All`, `GroupMember.Read.All` and `Application.Read.All`. Changing Directory Readers assignments takes Privileged Role Administrator rights, which a lab user doesn't have ([Enable Microsoft Entra authentication for SQL Server on Azure VMs](https://learn.microsoft.com/en-us/azure/azure-sql/virtual-machines/windows/configure-azure-ad-authentication-for-sql-vm)). The name of a system-assigned identity is the VM name.

  The instructor runs this in PowerShell, with your own `${NNN}` and `${suffix}` in the VM name:

  ```powershell
  $NNN    = '001'      # replace with your values
  $suffix = 'bmm1979'  # replace with your values
  Connect-MgGraph -Scopes "AppRoleAssignment.ReadWrite.All" -TenantId "<tenant id>"
  $Graph_SP = Get-MgServicePrincipal -Filter "DisplayName eq 'Microsoft Graph'"
  $MSI = Get-MgServicePrincipal -Filter "displayName eq 'sql${NNN}${suffix}'"
  foreach ($name in 'User.Read.All','GroupMember.Read.All','Application.Read.All') {
      $AAD_AppRole = $Graph_SP.AppRoles | Where-Object {$_.Value -eq $name}
      New-MgServicePrincipalAppRoleAssignment -ServicePrincipalId $MSI.Id -BodyParameter @{principalId=$MSI.Id; resourceId=$Graph_SP.Id; appRoleId=$AAD_AppRole.Id}
  }
  ```

  When the instructor confirms, check the result:

  1. In the search box at the top of the portal, type `Microsoft Entra ID`, then select **Microsoft Entra ID** under **Services**.
  2. In the left menu, select **Enterprise applications**.
  3. Set the **Application type** filter to **Managed identities**.
  4. Select `sql${NNN}${suffix}`, then select **Permissions**.

  Verify that the permissions list shows `User.Read.All`, `GroupMember.Read.All` and `Application.Read.All`.

---

- [ ] 13. Enable Microsoft Entra authentication on the SQL VM

  1. In the search box at the top of the portal, type `SQL virtual machines`, select **SQL virtual machines** under **Services**, and select `sql${NNN}${suffix}`.
  2. In the left menu, expand **Security** and select **Security Configuration** (A).
  3. Under **MICROSOFT ENTRA AUTHENTICATION**, select `Enable` (A in the second image).
  4. Check that **Managed identity type** (B) is `System-assigned managed identity`. The text under it (C) says the identity needs either the Microsoft Entra Directory Readers role or the three Graph app roles from step 12.
  5. Select **Apply** (D). The portal starts a deployment that takes a minute or two.

  ![The sql001bmm1979 SQL virtual machine menu with Security Configuration highlighted (A) under Security; Azure Key Vault integration and Microsoft Entra authentication both set to Disable](images/27-sec-config-before.png)

  ![Security Configuration: Microsoft Entra authentication Enable (A), Managed identity type System-assigned managed identity (B), the permission requirement text (C), Apply (D)](images/28-sec-config-entra.png)

  Verify that the deployment succeeds.

  If you see **The selected managed identity does not have enough permissions for Microsoft Entra authentication**, step 12 isn't finished.

  Microsoft Entra authentication lets people sign in to SQL Server with a Microsoft Entra account instead of a SQL password. SQL Server 2022 and later support it ([Enable Microsoft Entra authentication for SQL Server on Azure VMs](https://learn.microsoft.com/en-us/azure/azure-sql/virtual-machines/windows/configure-azure-ad-authentication-for-sql-vm)). **Managed identity type** is `System-assigned managed identity` because that's the identity you turned on in step 5. The setting only makes Entra sign-in possible. Nobody can sign in that way until a login exists, and you create yours in step 17.

---

## 3d. Connect and load the data

- [ ] 14. Upload the two files to the `scripts` container

  1. In the search box at the top of the portal, type `Storage accounts`, select **Storage accounts** under **Services**, and select `stlabuser${NNN}${suffix}`.
  2. In the left menu, expand **Data storage**, select **Containers**, and select `scripts`.
  3. Select **Upload** in the toolbar. The **Upload blob** pane opens.
  4. Select **Browse for files**. In the file chooser, type the path below in the address bar, press **Enter**, and choose `eshop-init.sql`. The pane shows `1 file(s) selected: eshop-init.sql` (A).

     ```text
     C:\labs\LAB03\assets
     ```
  5. Select **Upload** (B). Wait until the file appears in the list.
  6. Repeat actions 3 to 5 for `Load-eShopData.ps1`, which is in the same folder.

  ![The scripts container with the Upload blob pane: eshop-init.sql selected (A) and the Upload button (B)](images/25-upload-eshop-sql.png)

  ![The scripts container listing Load-eShopData.ps1 (2.26 KiB) and eshop-init.sql (21.95 KiB), authentication method Microsoft Entra user account](images/26-scripts-container.png)

  Verify that the container lists `Load-eShopData.ps1` and `eshop-init.sql` (A), and that **Authentication method** reads `Microsoft Entra user account`.

  You can upload with your own Microsoft Entra account because LAB02 gave you Storage Blob Data Contributor and turned off account key access.

  `eshop-init.sql` is the schema and seed data for [eShopOnWeb](https://github.com/dotnet-architecture/eShopOnWeb), a Microsoft sample ASP.NET Core store with a SQL Server back end. It creates two databases, `Microsoft.eShopOnWeb.CatalogDb` and `Microsoft.eShopOnWeb.Identity`. The schema comes from the project's Entity Framework Core migrations and the rows from its two seed classes, at the commit named in the file's header. The migration script was generated with `dotnet ef migrations script --idempotent`, so you can run it more than once. `Load-eShopData.ps1` runs on the VM, reads the SQL password from Key Vault, downloads `eshop-init.sql` from Blob Storage and runs it with `sqlcmd`. Neither file contains a password or your names, so step 16 passes your key vault and storage account to the script as parameters.

---

- [ ] 15. Connect to the VM with Bastion

  1. In the search box at the top of the portal, type `Virtual machines`, then select **Virtual machines** under **Services**.
  2. Select `sql${NNN}${suffix}`. Two resources carry this name (step 9), so make sure the one you open has the type **Virtual machine**.
  3. In the left menu, expand **Connect** and select **Bastion**.
  4. Under **Authentication**, set **Authentication Type** (A) to `VM Password`.
  5. In **Username** (B), type the username below.
  6. In **VM Password** (C), type the password below. It's the administrator password you set in step 2.
  7. Select **Connect** (D). A new browser tab opens with the VM desktop.

  ![The VM Bastion blade: Authentication type VM Password (A), username labAdmin (B), password (C), Connect (D)](images/34-bastion-connect.png)

  ```text
  labAdmin
  ```

  ```text
  P@55word2026!
  ```

  ![The Windows Server 2025 desktop in the Bastion tab with Server Manager open, the Start button marked (A), and the clipboard and full screen buttons at the top right](images/35-bastion-desktop.png)

  Verify that Server Manager is open.

  Windows Server can show an Azure Arc Setup pop-up in Server Manager. The VM already runs in Azure, so you don't need to onboard it to Azure Arc ([Connect Windows Server machines to Azure through Azure Arc Setup](https://learn.microsoft.com/en-us/azure/azure-arc/servers/onboard-windows-server)).

  8. In the VM, press the Windows key and **R** together, or use the Start button (A).
  9. In the **Open** field (A in the next image), type the command below and press Enter. A PowerShell window opens.

  ![The Run dialog opened with Windows key + R on the VM, with the Open field (A)](images/36-bastion-run-dialog.png)

  ```text
  powershell
  ```

  Verify that a PowerShell window is open on the VM. You use it in steps 16 and 17.

  The VM has no public IP and `database-nsg` only allows RDP from the Bastion subnet, so Bastion is the way in. The **Run command** blade in the portal isn't an alternative: for the lab user it lists no commands and shows a warning.

  ![The VM Run command blade: a warning that the list of commands is not available due to missing permissions or location-specific limitations (A), and No Run Commands found](images/37-run-command-unavailable.png)

  Bastion passes plain text between your browser and the session, which is how you paste the commands in steps 16 and 17. In Edge or Chrome, allow clipboard access when the browser asks, then paste with `Ctrl+V`. Files and passwords don't copy across ([Copy and paste to and from a VM via Bastion](https://learn.microsoft.com/en-us/azure/bastion/bastion-vm-copy-paste)).

---

- [ ] 16. Run the load script

  Run the block in the PowerShell window on the VM from step 15. It has to run there: the token request goes to `169.254.169.254`, the Instance Metadata Service, which you can reach only from inside the VM, and the token it returns is for the VM's own identity ([Azure Instance Metadata Service](https://learn.microsoft.com/en-us/azure/virtual-machines/instance-metadata-service)).

  1. Copy the next block on your desktop and replace the two example values in the first two lines with yours. Click inside the VM PowerShell window, paste with `Ctrl+V` and press Enter.

  ```powershell
  $NNN    = '001'      # replace with your values
  $suffix = 'bmm1979'  # replace with your values
  $sa = "stlabuser${NNN}${suffix}"
  $kv = "kv-labuser${NNN}-${suffix}"
  $u  = "https://$sa.blob.core.windows.net/scripts/Load-eShopData.ps1"
  $t  = (Invoke-RestMethod 'http://169.254.169.254/metadata/identity/oauth2/token?api-version=2018-02-01&resource=https://storage.azure.com/' -Headers @{Metadata='true'}).access_token
  Invoke-WebRequest $u -Headers @{Authorization="Bearer $t";'x-ms-version'='2023-11-03'} -OutFile C:\Load-eShopData.ps1
  powershell -ExecutionPolicy Bypass -File C:\Load-eShopData.ps1 -KeyVaultName $kv -StorageAccount $sa
  ```

  Verify that the output ends like this:

  ```text
  Reading the SQL password from Key Vault...
  Downloading the SQL file from Blob Storage...
  Running eshop-init.sql with C:\Program Files\Microsoft SQL Server\Client SDK\ODBC\180\Tools\Binn\SQLCMD.EXE ...
  Changed database context to 'Microsoft.eShopOnWeb.CatalogDb'.
  Changed database context to 'Microsoft.eShopOnWeb.Identity'.
  database                       catalog_items brands      types
  ------------------------------ ------------- ----------- -----------
  Microsoft.eShopOnWeb.CatalogDb            12           5           4
  Microsoft.eShopOnWeb.Identity              2           1           1
  Load complete.
  ```

  `CatalogDb` gets 12 catalog items, 5 brands and 4 types. `Identity` gets 2 users, 1 role and 1 role assignment, listed under the same column headings. If you also see `Warning! The maximum key length for a clustered index is 900 bytes` lines, they come from the standard ASP.NET Identity schema and the load still completes.

  The script stores no credential. It works like this:

  1. A request to `http://169.254.169.254/metadata/identity/oauth2/token` with the header `Metadata: true` and `resource=https://storage.azure.com/` returns a token for the VM's identity ([How to use managed identities for Azure resources on an Azure VM to acquire an access token](https://learn.microsoft.com/en-us/entra/identity/managed-identities-azure-resources/how-to-use-vm-token)).
  2. The blob download sends that token in an `Authorization: Bearer` header with an `x-ms-version` of 2017-11-09 or later ([Authorize with Microsoft Entra ID](https://learn.microsoft.com/en-us/rest/api/storageservices/authorize-with-azure-active-directory)). That works because key access is off on the account (LAB02) and `Storage Blob Data Reader` is assigned (step 11b).
  3. Inside the script, the same pattern with `resource=https://vault.azure.net` returns a Key Vault token, and a `GET` on `/secrets/sqladmin-password` returns the value ([Tutorial: Use a Windows VM/VMSS to access Azure resources](https://learn.microsoft.com/en-us/entra/identity/managed-identities-azure-resources/tutorial-windows-managed-identities-vm-access)). That works because `Key Vault Secrets User` is assigned (step 11a).

  If the output ends at `Load complete.`, both role assignments from step 11 work, because the script couldn't have read the blob or the secret without them.

  The script takes `-KeyVaultName` and `-StorageAccount` as mandatory parameters because those names contain your suffix, and the command above passes yours. The container (`scripts`), the blob (`eshop-init.sql`) and the secret (`sqladmin-password`) have the names from this lab.

  The script runs `sqlcmd` with `-C` and `-I`. `-C` trusts the server certificate. Without it the ODBC Driver 18 client rejects the instance's certificate with `The certificate chain was issued by an authority that is not trusted`. `-I` turns on quoted identifiers, which are off by default, and without it the Identity schema's indexes fail with `Msg 1934 ... 'QUOTED_IDENTIFIER'` ([sqlcmd utility](https://learn.microsoft.com/en-us/sql/tools/sqlcmd/sqlcmd-utility)). Running the script again is safe: it skips databases and rows that exist.

---

- [ ] 17. Create your Microsoft Entra login

  Still in the VM PowerShell window, replace the three example values in the first three lines with yours and paste the block. It reads the SQL password from Key Vault the way step 16 did, connects as `sqlAdmin`, creates a SQL Server login for your Entra account and adds it to `sysadmin`. It connects as `sqlAdmin` because that login is already a `sysadmin` and your Entra login doesn't exist yet.

  ```powershell
  $LabUserXXX = 'LabUser001'  # replace with your values
  $NNN        = '001'         # replace with your values
  $suffix     = 'bmm1979'     # replace with your values
  $upn = "${LabUserXXX}@msftlabs.org"
  $kv  = "kv-labuser${NNN}-${suffix}"
  $t   = (Invoke-RestMethod -Uri 'http://169.254.169.254/metadata/identity/oauth2/token?api-version=2018-02-01&resource=https%3A%2F%2Fvault.azure.net' -Headers @{Metadata='true'}).access_token
  $pw  = (Invoke-RestMethod -Uri "https://$kv.vault.azure.net/secrets/sqladmin-password?api-version=2016-10-01" -Headers @{Authorization="Bearer $t"}).value
  $sqlcmd = (Get-ChildItem 'C:\Program Files\Microsoft SQL Server' -Recurse -Filter SQLCMD.EXE | Select -First 1).FullName
  $q = @"
  IF NOT EXISTS (SELECT 1 FROM sys.server_principals WHERE name = N'$upn') CREATE LOGIN [$upn] FROM EXTERNAL PROVIDER;
  ALTER SERVER ROLE [sysadmin] ADD MEMBER [$upn];
  SELECT name, type_desc, is_disabled FROM sys.server_principals WHERE name IN (N'sqlAdmin', N'$upn');
  "@
  & $sqlcmd -S localhost -U sqlAdmin -P $pw -C -I -b -Q $q
  ```

  Verify that the output lists two logins, `sqlAdmin` and your user principal name:

  ```text
  name                      type_desc       is_disabled
  sqlAdmin                  SQL_LOGIN                 0
  LabUser001@msftlabs.org   EXTERNAL_LOGIN            0
  ```

  The second line shows the example name. Yours shows `${LabUserXXX}@msftlabs.org`.

  `CREATE LOGIN [user@tenant] FROM EXTERNAL PROVIDER` run in `master` creates a server login for a Microsoft Entra account, named by its user principal name ([Tutorial: Set up Microsoft Entra authentication for SQL Server with app registration](https://learn.microsoft.com/en-us/sql/relational-databases/security/authentication-access/azure-ad-authentication-sql-server-setup-tutorial)). It only succeeds if step 13 worked and the managed identity can query Microsoft Graph, so the output above is also your check that steps 12 and 13 worked. You add the login to `sysadmin`, the role with full control of the instance, so your lab user can administer it. SQL Server labels the Entra login `EXTERNAL_LOGIN`, next to the `SQL_LOGIN` you created in step 7.

---

## 3e. Send telemetry to the workspace

- [ ] 18. Recognize the deprecated Diagnostic settings blade

  1. In the search box at the top of the portal, type `Virtual machines`, select **Virtual machines** under **Services**, and select `sql${NNN}${suffix}` (the **Virtual machine**).
  2. In the left menu, expand **Monitoring** and select **Diagnostic settings**. The page is titled **Install Diagnostics Extension**.
  3. A banner (A) at the top of the page says the Azure Diagnostics extension is deprecated.
  4. Don't select anything here. Use **Insights (now Monitor)** (B) in the same **Monitoring** menu instead.

  ![The VM Diagnostic settings blade offering the Azure Diagnostics extension: a banner says it will be deprecated on March 31, 2026 (A), and the Insights (now Monitor) menu item is marked (B)](images/29-vm-diag-deprecated.png)

  Verify that the page is titled **Install Diagnostics Extension** and that **Insights (now Monitor)** is in the same menu.

  The Azure Diagnostics extension is the old way to collect data from inside a VM, and it was retired on March 31, 2026 ([Azure Diagnostics extension overview](https://learn.microsoft.com/en-us/azure/azure-monitor/agents/diagnostics-extension-overview)). The banner in the picture says the extension will be deprecated on March 31, 2026, a date that has passed.

  Data from inside the VM's operating system and applications is called guest data. To collect it you need the Azure Monitor Agent on the VM and a data collection rule (DCR), which says what to collect and where to send it. VM Insights installs the agent and creates a default DCR ([Monitor Azure Virtual Machines](https://learn.microsoft.com/en-us/azure/virtual-machines/monitor-vm)). NSGs, VNets and storage accounts use a diagnostic setting instead (LAB02, steps 19 to 21).

---

- [ ] 19. Enable VM Insights and point it at your workspace

  1. Open the VM `sql${NNN}${suffix}` as in step 18. In the left menu, expand **Monitoring** and select **Insights (now Monitor)**.
  2. In the toolbar, select **Monitor Settings** (A). The **Configure monitor** page opens on the **Capabilities** tab.
  3. On the **Capabilities** tab, the defaults are **OpenTelemetry metrics** (A in the second image) checked with a new Azure Monitor workspace, **[Classic] Log-based metrics** (B) unchecked, and a new **Data Collection Rule (DCR)** (C).
  4. Clear **OpenTelemetry metrics** (A in the third image).
  5. Check **[Classic] Log-based metrics** (B). A **Log Analytics workspace** line appears and shows `law-labuser${NNN}-${suffix}` (Central US), selected by default.
  6. Clear **Enable recommended alerts** (C). The third image still shows it ticked.
  7. Select **Review + enable**.
  8. On the review page (A in the fourth image), check that **OpenTelemetry metrics** is `No`, **Log-based metrics (classic)** is `Yes` and **Enable recommended alerts** is `No`.
  9. Check that **Log Analytics workspace** is `law-labuser${NNN}-${suffix}` (Central US) and **Data Collection Rule (DCR)** is `(New) msvmi-centralus-sql${NNN}${suffix}`.
  10. Select **Enable** (B).

  ![The VM Monitor page with Monitor Settings in the toolbar (A)](images/30-vm-insights.png)

  ![Configure monitor, default capabilities: OpenTelemetry metrics checked (A) with a new Azure Monitor workspace, Classic log-based metrics unchecked (B), new data collection rule (C)](images/31-monitor-config-default.png)

  The defaults send OpenTelemetry metrics to a new Azure Monitor workspace named `defaultazuremonitorworkspace-cus`. That's a different store from your Log Analytics workspace, and later labs query the VM's data in `law-labuser${NNN}-${suffix}`. So you switch to the classic log-based option, which writes there.

  ![Configure monitor with OpenTelemetry metrics unchecked (A), Classic log-based metrics checked with workspace law-labuser001-bmm1979 (B), Enable recommended alerts checkbox (C)](images/32-monitor-config-classic.png)

  ![Review + enable: OpenTelemetry metrics No, Log-based metrics (classic) Yes, workspace law-labuser001-bmm1979, DCR msvmi-centralus-sql001bmm1979, recommended alerts No (A), Enable (B)](images/33-monitor-review.png)

  Verify that the VM's **Settings** > **Extensions + applications** lists `AzureMonitorWindowsAgent` as succeeded, and that a data collection rule named `msvmi-centralus-sql${NNN}${suffix}` exists in your resource group.

  To confirm that data is arriving, open `law-labuser${NNN}-${suffix}`, select **Logs** in the left menu and run the query below.

  ```kql
  InsightsMetrics
  | where Computer == "sql${NNN}${suffix}"
  | summarize Records = count(), LastSeen = max(TimeGenerated) by Computer
  ```

  Verify that the result has one row for your VM with a `Records` count above zero. If it returns no rows, wait a few minutes and run it again.

  A data collection rule says what the agent collects and where it sends it, and it only takes effect once it's associated with the VM, which the portal does for you here. The rule routes the classic log-based performance data to `law-labuser${NNN}-${suffix}`. Recommended alerts are off because LAB05 builds alerting.

  > **Would you like to know more?** [Enable VM monitoring in Azure Monitor](https://learn.microsoft.com/en-us/azure/azure-monitor/vm/vm-enable-monitoring)

---

## Check your work

Your resource group now holds the SQL VM `sql${NNN}${suffix}` with its network interface, four disks and the `msvmi-centralus-sql${NNN}${suffix}` data collection rule, plus the SQL virtual machine resource, the `sqladmin-password` secret, the two role assignments for the VM identity and the two files in the `scripts` container.

[Lab guides](../LabGuides.md) | [Previous: LAB02 - Storage Account, Secrets Management, and Log Collection](../LAB02/lab02.md) | [Next: LAB04 - Web tier: load balancer and two Ubuntu VMs](../LAB04/lab04.md)

<!--
PROMPT (owner, kept verbatim):

> PROMPT: 3. Lab03: x1 Windows MSSQL VM (Latest SKU)
>    - SQL Extension (Developer)
>    - Allow Auth via ENTRA (LabUser001) & sqlAdmin (SQL Auth)
>    - Put password Windows Admin (Username: labAdmin) and (Password: P@55word2026!)
>    - System-Assigned Managed Identity -> Keyvault
>    - Networking: [database] subnet
>    - Configure Logging/Telementry to LAW
>    - Create script to load data and tables into Database
>    - Document the process of loading data
-->
