# Recovery runbook for the LAB-${LabUserXXX} workloads

<!-- Before you upload this file, replace the three placeholders with your own values (LAB06, step 8). -->

This runbook tells the SRE agent how to recover the lab web tier and the SQL Server VM. It applies to the resource group `LAB-${LabUserXXX}` in Central US. The agent only starts things that stopped. It never deletes, resizes, or changes network, identity or access settings.

## Environment

| Item                 | Value                                                                    |
| -------------------- | ------------------------------------------------------------------------ |
| Resource group       | `LAB-${LabUserXXX}`                                                      |
| Web VMs              | `web${NNN}${suffix}z1` (zone 1) and `web${NNN}${suffix}z2` (zone 2), Ubuntu 24.04 |
| Web services on a VM | `nginx` (port 80) and `eshop` (systemd service, 127.0.0.1:5000)          |
| Load balancer        | `lb-labuser${NNN}`, probe `probe-health` (HTTP 80, path `/health`)       |
| SQL VM               | `sql${NNN}${suffix}`, Windows Server, SQL Server 2025 Developer          |
| SQL service          | `MSSQLSERVER` (display name `SQL Server (MSSQLSERVER)`), depends: `SQLSERVERAGENT` |
| Workspace            | `law-labuser${NNN}-${suffix}`                                            |

## A web VM is powered off

Alert rule: `alert-web-vm-off-labuser${NNN}`. Signal: a web VM was deallocated or powered off.

1. Read the power state of the VM named in the alert:
   `az vm get-instance-view -g LAB-${LabUserXXX} -n <vm-name> --query "instanceView.statuses[?starts_with(code,'PowerState/')].code" -o tsv`
2. If the state is `PowerState/deallocated` or `PowerState/stopped`, start it:
   `az vm start -g LAB-${LabUserXXX} -n <vm-name>`
3. Confirm the state is `PowerState/running`.
4. Confirm the web services came back. Run on the VM:
   `az vm run-command invoke -g LAB-${LabUserXXX} -n <vm-name> --command-id RunShellScript --scripts "systemctl is-active nginx eshop; wget --spider -S http://127.0.0.1/health 2>&1 | head -n 3"`
   Expect `active`, `active` and `HTTP/1.1 200 OK`. The load balancer probe marks the VM healthy again within a minute. Don't use `curl` in guest scripts: the agent's command validation rejects scripts that contain it.
5. Find out who stopped the VM: read the activity log for the VM and report the caller in the summary.

## The SQL Server service is not running

Alert rule: `alert-sqlservice-labuser${NNN}`. Signal: Windows event 7036 in the System log says the `SQL Server (MSSQLSERVER)` service entered the stopped state.

1. Confirm the VM `sql${NNN}${suffix}` is running. If it is deallocated, start it first with `az vm start`.
2. Check the service:
   `az vm run-command invoke -g LAB-${LabUserXXX} -n sql${NNN}${suffix} --command-id RunPowerShellScript --scripts "Get-Service MSSQLSERVER,SQLSERVERAGENT | Format-Table Name,Status"`
3. If `MSSQLSERVER` is `Stopped`, start it and then the agent service:
   `az vm run-command invoke -g LAB-${LabUserXXX} -n sql${NNN}${suffix} --command-id RunPowerShellScript --scripts "Start-Service MSSQLSERVER; Start-Service SQLSERVERAGENT; Get-Service MSSQLSERVER,SQLSERVERAGENT | Format-Table Name,Status"`
4. Confirm `MSSQLSERVER` is `Running`.
5. Confirm the store works again: on one web VM, `wget --spider -S http://127.0.0.1/health 2>&1 | head -n 3` shows `HTTP/1.1 200 OK`.
6. If the service doesn't start after two attempts, read the last System log events for it and report them without changing anything else:
   `Get-WinEvent -FilterHashtable @{LogName='System'; ProviderName='Service Control Manager'} -MaxEvents 10 | Format-List TimeCreated,Message`

## Report

End every investigation with a short summary: what fired, what you found, what you changed, and the result of the verification step.
