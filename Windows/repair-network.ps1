# Triage network repair. Runs as SYSTEM from the "Triage Network Repair" scheduled task, which the installer sets up
# once (with the admin rights it already has). Triage starts it whenever its own firewall check finds a problem, so the
# iPhone can always reach this PC without anyone clicking "Open the ports" again.
# It only touches Triage's own firewall rules. It never changes the network's Public/Private setting.
$ErrorActionPreference = 'SilentlyContinue'
$exe = Join-Path $PSScriptRoot 'Triage.exe'

# 1. Block rules Windows made for Triage (when its "allow access?" prompt was dismissed) beat any allow rule: remove them.
Get-NetFirewallApplicationFilter | Where-Object { $_.Program -like '*\Triage.exe' } |
    Get-NetFirewallRule | Where-Object { $_.Action -eq 'Block' -and $_.Direction -eq 'Inbound' } | Remove-NetFirewallRule
Get-NetFirewallRule -DisplayName 'Triage*' | Where-Object { $_.Action -eq 'Block' } | Remove-NetFirewallRule

# 2. Triage's own allow rules, for this copy of Triage.exe.
netsh advfirewall firewall delete rule name=Triage | Out-Null
netsh advfirewall firewall add rule name=Triage dir=in action=allow program="$exe" enable=yes profile=any | Out-Null
netsh advfirewall firewall add rule name=Triage dir=in action=allow protocol=TCP localport=52384 enable=yes profile=any | Out-Null
netsh advfirewall firewall add rule name=Triage dir=in action=allow protocol=UDP localport=52385 enable=yes profile=any | Out-Null
netsh advfirewall firewall add rule name=Triage dir=in action=allow protocol=UDP localport=5353 enable=yes profile=any | Out-Null
