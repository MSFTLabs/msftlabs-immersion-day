[Lab guides](../LabGuides.md) | [Next: LAB02 - Storage Account, Secrets Management, and Log Collection](../LAB02/lab02.md)

# LAB01 - Create Virtual Networking

You build a virtual network with three subnets and put a network security group (NSG) on two of them. The web servers go in `frontend` (LAB04), SQL Server goes in `database` (LAB03), and Azure Bastion gets its own subnet so you can reach the VMs without giving them public IPs.

The internet reaches `frontend` and nothing else. `frontend` reaches `database` on the SQL Server port. You reach both through Bastion. The NSGs in step 8 enforce that, and everything in the later labs depends on this network.

## Before you start

- [ ] Signed in to `https://portal.azure.com` as your lab user, `${LabUserXXX}@msftlabs.org`.
- [ ] You can see your resource group, `LAB-${LabUserXXX}`. You're Owner on it. It's the only resource group you use in these labs.
- [ ] You know your lab user name and number (the table below).

Replace these placeholders with your own values wherever they appear:

| Placeholder     | Meaning                                      | Example value |
| --------------- | -------------------------------------------- | ------------- |
| `${LabUserXXX}` | your lab user name, with the capital letters | `LabUser001`  |
| `${NNN}`        | the three-digit number of your lab user      | `001`         |

## Steps

- [ ] 1. Open your resource group in the portal

  ![Step 1: the Azure portal with your resource group selected](image/lab01/1795528092614.png)

  1. Open **Microsoft Edge** on your lab desktop.
  2. Select the address bar, type this address and press **Enter**:

     ```text
     https://portal.azure.com
     ```
  3. If the portal asks you to sign in, sign in as `${LabUserXXX}@msftlabs.org`. The portal opens on the **Home** page.
  4. On **Home**, under **Resources** > **Recent**, select your resource group, `LAB-${LabUserXXX}`. If it isn't listed, select **Resource groups** under **Azure services** and select `LAB-${LabUserXXX}` in the list.

  Verify that the page title is `LAB-${LabUserXXX}`.

  This is the resource group everything in these labs goes into. It doesn't set the region of what's in it, so you choose the region on every resource. Here that's always **(US) Central US** ([Manage resource groups](https://learn.microsoft.com/en-us/azure/azure-resource-manager/management/manage-resource-groups-portal)).

---

- [ ] 2. Create the virtual network

  ![Step 2: the Create virtual network wizard](image/lab01/1795530462068.png)

  1. In your resource group, select **Create**. In the Marketplace search box, type `Virtual network`, then select the **Virtual network** card. The **Create virtual network** wizard opens on the **Basics** tab.
  2. Under **Project details**, leave **Subscription** on the default.
  3. Leave **Resource group** on your existing group, `LAB-${LabUserXXX}`. Don't select **Create new**.
  4. Under **Instance details**, set **Virtual network name** to the name below.
  5. Open the **Region** list and select `(US) Central US`. The list opens on `(US) East US`, so change it.
  6. Select **Next** at the bottom of the page.

  ```text
  labuser${NNN}-vnet
  ```

  Verify that the tab shows your group, the name `labuser${NNN}-vnet`, and **(US) Central US**.

  A virtual network is your private network in Azure. Resources in the same VNet can reach each other by default, and resources in different VNets can't unless you connect the VNets. A VNet lives in one region and everything attached to it has to be in that region, so anything you add to this network later goes in Central US too ([Azure virtual networks and subnets](https://learn.microsoft.com/en-us/azure/networking/design-guide/vnets-subnets)).

  You give the VNet a range of private IP addresses, written in CIDR notation, and the VNet hands those addresses out to the resources you attach. The number after the slash is how many bits of the address are fixed. `10.0.0.0/16` fixes the first 16 and leaves 65,536 addresses, `10.0.0.0` to `10.0.255.255`. A `/24` is 256 addresses and a `/26` is 64, so a bigger number after the slash means a smaller range.

  `10.0.0.0/16` sits inside `10.0.0.0/8`, one of the three private ranges reserved by RFC 1918 along with `172.16.0.0/12` and `192.168.0.0/16`. Microsoft recommends those for VNets ([IP address planning for Azure virtual networks](https://learn.microsoft.com/en-us/azure/networking/design-guide/ip-planning)). Two networks with overlapping ranges can't be connected to each other later, so in a real environment you agree the range with whoever runs the other networks ([Create, change, or delete a virtual network](https://learn.microsoft.com/en-us/azure/virtual-network/manage-virtual-network)).

---

- [ ] 3. Enable Azure Bastion

  ![Step 3: the Security tab with Enable Azure Bastion ticked](image/lab01/1795530550778.png)

  1. On the **Security** tab (you arrive here from **Next**), tick **Enable Azure Bastion**. Two fields appear under it.
  2. Leave **Azure Bastion host name** and **Azure Bastion public IP address** on the names the portal fills in (`labuser${NNN}-vnet-Bastion` and `(New) labuser${NNN}-vnet-bastion`).
  3. Leave **Enable Azure Firewall** and **Enable Azure DDoS Network Protection** unticked.
  4. Select **Next**.

  Verify that Bastion is ticked and both names are filled in.

  Bastion is a managed jump host that lives in your VNet and reaches VMs on their private IPs. The VMs need no public IP, agent or client software. You get RDP or SSH from the portal over TLS on port 443. You'll use it to reach the VMs in `frontend` and `database`, so SSH and RDP never have to be open to the internet ([What is Azure Bastion?](https://learn.microsoft.com/en-us/azure/bastion/bastion-overview)).

  This lab uses the Basic SKU. Basic deploys two instances, each an Azure-managed VM. Bastion needs its own public IP, SKU Standard with Static allocation. That IP belongs to Bastion, not to your VMs ([Bastion configuration settings](https://learn.microsoft.com/en-us/azure/bastion/configuration-settings)).

  You leave Azure Firewall and DDoS Network Protection off. Azure Firewall is a separate service that filters traffic centrally across VNets and subscriptions, up to the application layer, whereas NSGs filter at the network layer inside each subscription. NSGs are all this lab needs ([Azure Firewall FAQ](https://learn.microsoft.com/en-us/azure/firewall/firewall-faq)). DDoS Network Protection adds extra defences for resources in a VNet that have public IPs, but every Azure customer already gets basic DDoS protection without it ([DDoS protection for Azure networks](https://learn.microsoft.com/en-us/azure/networking/design-guide/ddos)).

---

- [ ] 4. Check the address space and subnets

  ![Step 4: the Address space tab with address space 10.0.0.0/16 and only AzureBastionSubnet](image/lab01/1795530598664.png)

  1. On the **Address space** tab, check that the address space is `10.0.0.0/16` (**Starting address** `10.0.0.0`, **Size** `/16`). If it differs, change it.
  2. The only subnet in the list should be `AzureBastionSubnet`, `10.0.1.0 - 10.0.1.63`, `/26 (64 addresses)`. The portal created it for you. If any other subnet is listed, select the bin icon on its row.
  3. If the **Add a subnet** pane is open on the right, select **Cancel**. You add `frontend` and `database` in step 7.
  4. Select **Next**.

  Verify that `AzureBastionSubnet` is the only subnet under `10.0.0.0/16`.

  Bastion needs a subnet to itself, named exactly `AzureBastionSubnet`, `/26` or larger, in the same VNet and resource group as the Bastion host ([Bastion configuration settings](https://learn.microsoft.com/en-us/azure/bastion/configuration-settings)).

  The portal picked `10.0.1.0/26` for it. In step 7 you add `frontend` as `10.0.0.0/24` and `database` as `10.0.2.0/24`. A subnet is a range of addresses inside the VNet's address space, so these are three separate slices of `10.0.0.0/16`, and the space between them is free for more subnets.

  Azure reserves five addresses in every subnet: the first four and the last. That leaves 59 usable in a `/26` and 251 in a `/24` ([Azure virtual networks and subnets](https://learn.microsoft.com/en-us/azure/networking/design-guide/vnets-subnets)).

---

- [ ] 5. Add the tag

  ![Step 5: the Tags tab with the LabUser tag](image/lab01/1795530786402.png)

  1. On the **Tags** tab, enter `LabUser` in the first **Name** box. If the list suggests `LabUser`, select it.
  2. Enter your lab user name, `${LabUserXXX}`, in the first **Value** box.
  3. Select **Review + create**.

  ```text
  LabUser
  ```

  ```text
  ${LabUserXXX}
  ```

  Verify that the tab lists `LabUser` = `${LabUserXXX}` in the first row.

  The tag is a name and value attached to a resource, here the owner. Azure doesn't copy tags down from the resource group or subscription, so each resource needs its own. Tag values are case-sensitive, so `${LabUserXXX}` and the same name in lower case are different values ([Use tags to organize your Azure resources](https://learn.microsoft.com/en-us/azure/azure-resource-manager/management/tag-resources)).

  This wizard tags the VNet and the Bastion host. It doesn't tag the Bastion public IP.

---

- [ ] 6. Review and create the VNet

  ![Step 6: the deployment overview page while the deployment is in progress](image/lab01/1795530970604.png)

  1. On **Review + create**, wait for **Validation passed**.
  2. Check the summary against step 2: your resource group, the name `labuser${NNN}-vnet` and **(US) Central US**.
  3. Select **Create**. The portal opens the deployment page, which lists `labuser${NNN}-vnet` (Virtual network) and `labuser${NNN}-vnet-bastion` (Public IP address) while it runs.
  4. Wait until the page stops saying **Deployment is in progress**. The Bastion host isn't in that list yet, so look for it in your resource group.
  5. Open your resource group, `LAB-${LabUserXXX}`, and look at its resource list.

  Verify that when the deployment finishes, your resource group lists at least the VNet, the Bastion host and the Bastion public IP.

---

- [ ] 7. Add the `frontend` and `database` subnets

  Create `frontend` first, then `database`. Leave every field not named below on its default.

  **Create `frontend`.**

  ![Step 7: the Add a subnet form for frontend with Subnets (A), + Subnet (B) and Add (C) marked](image/lab01/1795531738594.png)

  1. In your resource group, select the virtual network `labuser${NNN}-vnet`.
  2. In the left menu, under **Settings**, select **Subnets** (A).
  3. On the toolbar, select **+ Subnet** (B).
  4. In **Name**, type `frontend`:

     ```text
     frontend
     ```
  5. Set **Starting address** to `10.0.0.0` and **Size** to `/24 (256 addresses)`. If the pane opens with `10.0.0.64` and `/26 (64 addresses)`, change both.
  6. Leave **Enable private subnet (no default outbound access)** ticked, then select **Add** (C).

  Verify that the **Subnets** list shows `frontend` with `10.0.0.0/24` and 251 available IPs.

  **Create `database`.**

  ![Step 7: the Add a subnet form for database with the name (A), the starting address and size (B) and the Enable private subnet checkbox cleared (C)](image/lab01/step07-database-subnet-top.png)

  1. On the toolbar, select **+ Subnet** again.
  2. In **Name** (A), type `database`:

     ```text
     database
     ```
  3. Set **Starting address** to `10.0.2.0` and **Size** to `/24 (256 addresses)` (B). The pane may already show these values.
  4. Clear **Enable private subnet (no default outbound access)** (C). It's ticked by default.

  ![Step 7: the lower half of the Add a subnet form with Delegate subnet to a service set to None (A) and the Add button (B)](image/lab01/step07-database-subnet-delegation.png)

  5. Scroll down, leave **Delegate subnet to a service** on `None` (A), and select **Add** (B).

  Verify that **Settings** > **Subnets** shows:

  | Subnet                 | Range           | Addresses              |
  | ---------------------- | --------------- | ---------------------- |
  | `AzureBastionSubnet` | `10.0.1.0/26` | 10.0.1.0 to 10.0.1.63  |
  | `frontend`           | `10.0.0.0/24` | 10.0.0.0 to 10.0.0.255 |
  | `database`           | `10.0.2.0/24` | 10.0.2.0 to 10.0.2.255 |

  The **Delegated to** column is empty (`-`) for all three.

  Each tier of the application gets its own subnet. That's Microsoft's guideline ([Azure virtual networks and subnets](https://learn.microsoft.com/en-us/azure/networking/design-guide/vnets-subnets)), and the reason is that an NSG or a route table attached to a subnet applies to everything in it. An NSG can also be attached to a single network interface ([Diagnose a virtual machine network traffic filter problem](https://learn.microsoft.com/en-us/azure/virtual-network/diagnose-network-traffic-filter-problem)). The web servers have to accept traffic from the internet and the database must not, so they can't share a subnet. Bastion needs its own too, as you saw in step 4.

  A VM with no explicit outbound method gets a default outbound public IP, so it can reach the internet. Microsoft owns that address and can change it without notice. **Enable private subnet** turns this off, so VMs in the subnet need a NAT gateway, a public IP or a load balancer outbound rule to reach the internet ([Default outbound access in Azure](https://learn.microsoft.com/en-us/azure/virtual-network/ip-services/default-outbound-access)).

  `frontend` is private. In LAB04 the load balancer's outbound rule gives the web VMs their internet access. `database` isn't private. The SQL Server VM in LAB03 needs outbound access to Microsoft Entra ID for sign-in, and the default outbound IP gives it that ([Enable Microsoft Entra authentication for SQL Server on Azure VMs](https://learn.microsoft.com/en-us/azure/azure-sql/virtual-machines/windows/configure-azure-ad-authentication-for-sql-vm)).

  Delegating a subnet hands it to one Azure service, which then deploys its own instances into it and sets up its own network rules ([What is subnet delegation?](https://learn.microsoft.com/en-us/azure/virtual-network/subnet-delegation-overview)). Both subnets here hold ordinary VMs, so **Delegate subnet to a service** stays on `None`.

---

- [ ] 8. Create the NSGs and attach them to the subnets

  An NSG is a list of rules that allow or deny traffic by source, destination, port and protocol. Every rule has a direction (inbound or outbound), a priority from 100 to 4096 and an action. Azure checks the rules from the lowest number up and stops at the first match. An NSG can be attached to a subnet, to a network interface, or to both ([Network security groups overview](https://learn.microsoft.com/en-us/azure/virtual-network/network-security-groups-overview)). Here you attach one to each subnet.

  The rules do this. The internet can reach `frontend` on port 80 only. Bastion can reach `frontend` on 22 and `database` on 3389. `frontend` can reach `database` on 1433. Every other inbound connection is denied. `database-nsg` gets three inbound rules and `frontend-nsg` gets four.

  The ports are the standard ones: 22 for SSH, 3389 for RDP ([Configure NSG rules for Azure Bastion](https://learn.microsoft.com/en-us/azure/bastion/bastion-nsg)), 1433 for SQL Server ([Connect to a SQL Server virtual machine on Azure](https://learn.microsoft.com/en-us/azure/azure-sql/virtual-machines/windows/ways-to-connect-to-sql)) and 80 for HTTP. In every rule you leave **Source port ranges** on `*`. A client picks its own source port, so only the destination port matters.

  Do 8a to 8c for `database-nsg`, then 8d repeats them for `frontend-nsg`.

  - [ ] 8a. Create the NSG

    ![Step 8a: the Marketplace search for Network Security Group with the Network security group card marked](image/lab01/1795532504063.png)

    1. Open your resource group, `LAB-${LabUserXXX}`, and select **Create**. The Marketplace opens.
    2. In the search box, type `Network Security Group`.
    3. Select the **Network security group** card, published by Microsoft and labelled **Azure Service**. The **Create network security group** wizard opens on the **Basics** tab.
    4. On **Basics**, leave **Subscription** on the default and select your resource group, `LAB-${LabUserXXX}`.
    5. Set **Name** to the name below and **Region** to `(US) Central US`.
    6. Select **Next: Tags**.
    7. On **Tags**, enter `LabUser` as the **Name** and your lab user name, `${LabUserXXX}`, as the **Value**.
    8. Select **Review + create**, wait for the validation to finish, then select **Create**.

    ```text
    database-nsg
    ```

    ![Step 8a: the Review + create tab of the network security group wizard, running final validation, with the Basics and Tags summary](image/lab01/1795532674216.png)

    Verify that `database-nsg` is in your resource group.
  - [ ] 8b. Add the rules

    ![Step 8b: adding the Deny-All-Inbound inbound security rule with the pane fields outlined](image/lab01/1795533210134.png)

    Add the deny rule first, then the two allow rules. The letters match the circles in the screenshots.

    **Rule 1: `Deny-All-Inbound`.**

    1. Open `database-nsg`. In the left menu, under **Settings**, select **Inbound security rules**.
    2. On the toolbar, select **+ Add**. The **Add inbound security rule** pane opens on the right.
    3. Set **Source** (A) to `Any` and **Destination** to `Any`.
    4. Set **Destination port ranges** (D) to `*`, **Protocol** (E) to `Any` and **Action** to `Deny`. The pane opens with **Action** on `Allow`, so select the `Deny` radio button.
    5. Set **Priority** (F) to `4096` and **Name** (G) to the name below.
    6. Select **Add**.

    ```text
    Deny-All-Inbound
    ```

    The first screenshot also shows an `Allow-Frontend-to-MySQL` rule. Ignore it. You don't add one.

    **Rule 2: `Allow-Frontend-to-SQL`.**

    ![Step 8b: the Add inbound security rule pane for Allow-Frontend-to-SQL with Source (A), source CIDR (B), destination CIDR (C), destination port (D), protocol (E), priority (F), name (G) and Add (H)](image/lab01/step08-database-nsg-sql-rule.png)

    1. Select **+ Add** again.
    2. Set **Source** (A) to `IP Addresses` and **Source IP addresses/CIDR ranges** (B) to `10.0.0.0/24`.
    3. Set **Destination** to `IP Addresses` and **Destination IP addresses/CIDR ranges** (C) to `10.0.2.0/24`.
    4. Set **Destination port ranges** (D) to `1433` and **Protocol** (E) to `TCP`.
    5. Set **Priority** (F) to `100` and **Name** (G) to the name below, then select **Add** (H).

    ```text
    Allow-Frontend-to-SQL
    ```

    **Rule 3: `Allow-Bastion-RDP`.**

    ![Step 8b: the same pane for Allow-Bastion-RDP with source 10.0.1.0/26 and destination port 3389](image/lab01/step08-database-nsg-rdp-rule.png)

    1. Select **+ Add** again.
    2. Set **Source** (A) to `IP Addresses` and **Source IP addresses/CIDR ranges** (B) to `10.0.1.0/26`.
    3. Set **Destination** to `IP Addresses` and **Destination IP addresses/CIDR ranges** (C) to `10.0.2.0/24`.
    4. Set **Destination port ranges** (D) to `3389` and **Protocol** (E) to `TCP`.
    5. Set **Priority** (F) to `110` and **Name** (G) to the name below, then select **Add** (H).

    ```text
    Allow-Bastion-RDP
    ```

    ![Step 8b: the database-nsg inbound rules list with Allow-Frontend-to-SQL at 100 and Allow-Bastion-RDP at 110 (A) above Deny-All-Inbound at 4096](image/lab01/step08-database-nsg-rules.png)

    Verify that **Inbound security rules** lists `Allow-Frontend-to-SQL` (100) and `Allow-Bastion-RDP` (110) (A) above `Deny-All-Inbound` (4096), then the three default rules (65000, 65001, 65500).
  - [ ] 8c. Associate the NSG with its subnet

    ![Step 8c: associating the NSG with a subnet](image/lab01/1795533518737.png)

    1. In `database-nsg`, in the left menu under **Settings**, select **Subnets**.
    2. On the toolbar, select **+ Associate**.
    3. In **Virtual network**, select `labuser${NNN}-vnet (LAB-${LabUserXXX})`.
    4. In **Subnet**, select `database`.
    5. Select **OK**.

    If the list says **No results.** after you select **OK**, wait a few seconds and it fills in.

    Verify that the `database` subnet shows in the NSG's subnet list.
  - [ ] 8d. Repeat for `frontend-nsg`

    Repeat 8a to 8c for the `frontend` subnet. Use the NSG name below, add the deny rule first and then the three allow rules, and in 8c select the `frontend` subnet.

    ```text
    frontend-nsg
    ```

    **Rule 1: `Deny-All-Inbound`.** Add it with the same values as rule 1 in 8b.

    **Rule 2: `Allow-Bastion-SSH`.**

    1. Select **+ Add**.
    2. Set **Source** to `IP Addresses` and **Source IP addresses/CIDR ranges** to `10.0.1.0/24`.
    3. Set **Destination** to `Any`.
    4. Set **Destination port ranges** to `22` and **Protocol** to `TCP`.
    5. Set **Priority** to `100` and **Name** to the name below, then select **Add**.

    ```text
    Allow-Bastion-SSH
    ```

    **Rule 3: `Allow-LB-Probe`.**

    A service tag is a named group of IP prefixes that Azure keeps up to date, so you don't type the addresses. `AzureLoadBalancer` is the tag for the load balancer's health probes ([Service tags overview](https://learn.microsoft.com/en-us/azure/virtual-network/service-tags-overview)).

    1. Select **+ Add**.
    2. Set **Source** to `Service Tag`, then set the **Source service tag** box under it to `AzureLoadBalancer`.
    3. Set **Destination** to `Any`.
    4. Set **Destination port ranges** to `*` and **Protocol** to `Any`.
    5. Set **Priority** to `110` and **Name** to the name below, then select **Add**.

    ```text
    Allow-LB-Probe
    ```

    **Rule 4: `Allow-Web`.**

    1. Select **+ Add**.
    2. Set **Source** to `Service Tag`, then set the **Source service tag** box under it to `Internet`.
    3. Set **Destination** to `IP Addresses` and **Destination IP addresses/CIDR ranges** to `10.0.0.0/24`.
    4. Set **Destination port ranges** to `80` and **Protocol** to `TCP`.
    5. Set **Priority** to `120` and **Name** to the name below, then select **Add**.

    ```text
    Allow-Web
    ```

    Verify that `frontend-nsg` lists its four rules and the `frontend` subnet.

    ![Step 8d: the VNet Subnets page with no delegation on database (A) and database-nsg attached to it (B)](image/lab01/step07-subnets-after.png)

    Open the virtual network `labuser${NNN}-vnet` and, in the left menu under **Settings**, select **Subnets**.

    Verify that `database` shows `database-nsg` under **Security group** (B) and `-` under **Delegated to** (A), and that `frontend` shows `frontend-nsg`.

  Azure checks the rules from the lowest priority number up, and the first one that matches decides what happens to the traffic. Valid priorities are 100 to 4096 ([Network security groups overview](https://learn.microsoft.com/en-us/azure/virtual-network/network-security-groups-overview)).

  Azure also adds default rules to every NSG, at 65000 and above. You can't delete them, but any rule with a lower number gets checked first and overrides them.

  | Priority | Default rule                      | Effect                                            |
  | -------- | --------------------------------- | ------------------------------------------------- |
  | 65000    | `AllowVNetInBound`              | Allows VirtualNetwork to VirtualNetwork, any port |
  | 65001    | `AllowAzureLoadBalancerInBound` | Allows AzureLoadBalancer to anywhere              |
  | 65500    | `DenyAllInBound`                | Denies everything else                            |

  The outbound defaults are `AllowVnetOutBound` (65000), `AllowInternetOutBound` (65001) and `DenyAllOutBound` (65500).

  That's why each NSG ends with `Deny-All-Inbound` at 4096. Without it, `AllowVNetInBound` at 65000 would let any VM in the VNet reach any other VM on any port. With it, only the rules above it get through. For `database-nsg` that's `frontend` to SQL Server on port 1433 and the Bastion subnet to RDP on port 3389, and nothing else.

  Two of the rules use service tags instead of addresses. A service tag is a name for a group of IP addresses that Azure keeps up to date. `Internet` stands for public addresses, so `Allow-Web` lets any client on the internet reach port 80 on `frontend`. `AzureLoadBalancer` stands for the load balancer's health probes, which come from `168.63.129.16`. Azure's default rule for them is at 65001, below your deny at 4096, so the deny would block them. `Allow-LB-Probe` at 110 lets them through.

  Bastion connects to a VM from inside `AzureBastionSubnet`, so the NSG on the VM's subnet has to allow it: RDP on 3389 for a Windows VM, SSH on 22 for a Linux one. That's `Allow-Bastion-RDP` on `database` and `Allow-Bastion-SSH` on `frontend`. The Bastion subnet itself needs no inbound rule for those ports ([Configure NSG rules for Azure Bastion](https://learn.microsoft.com/en-us/azure/bastion/bastion-nsg)). The RDP rule's source is `10.0.1.0/26`, the Bastion subnet. The SSH rule's source is `10.0.1.0/24`, which covers the Bastion subnet and the rest of the `10.0.1.x` block.

  NSGs track connections. When you allow a connection in, the reply goes back out without an outbound rule, and the same works the other way round. This lab has no outbound rules because the outbound defaults already allow traffic to the VNet and the internet. A rule change only affects new connections, so a session that's already open stays open ([Network security groups overview](https://learn.microsoft.com/en-us/azure/virtual-network/network-security-groups-overview)).

  Once a VM exists you can see which rules apply to it. Open the VM's network interface and select **Effective security rules** under **Help**. You get the rules from the subnet's NSG and the NIC's NSG together, defaults included. You can't try it here yet, since there are no VMs ([Diagnose a virtual machine network traffic filter problem](https://learn.microsoft.com/en-us/azure/virtual-network/diagnose-network-traffic-filter-problem)).


  > **Would you like to know more?** [Create, change, or delete a network security group](https://learn.microsoft.com/en-us/azure/virtual-network/manage-network-security-group)
  >

---

## Check your work

Your resource group now holds the VNet `labuser${NNN}-vnet`, the Bastion host `labuser${NNN}-vnet-Bastion` with its public IP `labuser${NNN}-vnet-bastion`, and your NSGs `frontend-nsg` and `database-nsg`.

[Lab guides](../LabGuides.md) | [Next: LAB02 - Storage Account, Secrets Management, and Log Collection](../LAB02/lab02.md)
