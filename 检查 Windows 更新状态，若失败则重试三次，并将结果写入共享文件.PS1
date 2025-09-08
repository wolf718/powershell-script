#================ 自定义参数 =================#
$SharedFile = "\\共享文件路径\WindowsUpdateStatus.txt"   # 修改为你的共享文件路径
$RetryCount = 3  # 失败重试次数
#============================================#

$Hostname = $env:COMPUTERNAME
$UpdateStatus = "未知"

function Clear-UpdateCache {
   Write-Host ">>> 停止 Windows Update 相关服务并清理缓存..."

   Try {
       Stop-Service -Name wuauserv -Force -ErrorAction SilentlyContinue
       Stop-Service -Name bits -Force -ErrorAction SilentlyContinue
       Stop-Service -Name cryptsvc -Force -ErrorAction SilentlyContinue

       Remove-Item -Path "$env:windir\SoftwareDistribution" -Recurse -Force -ErrorAction SilentlyContinue
       Remove-Item -Path "C:\Windows\ccmcache" -Recurse -Force -ErrorAction SilentlyContinue

       Start-Service -Name wuauserv -ErrorAction SilentlyContinue
       Start-Service -Name bits -ErrorAction SilentlyContinue
       Start-Service -Name cryptsvc -ErrorAction SilentlyContinue

       Write-Host ">>> 缓存清理完成"
   } Catch {
       Write-Host "清理缓存时出错: $_"
   }
}

function Get-WindowsUpdateStatus {
   try {
       $updates = Get-WmiObject -Class Win32_QuickFixEngineering | Sort-Object -Property InstalledOn -Descending
       if ($updates.Count -gt 0) {
           return "成功(最后更新: $($updates[0].InstalledOn))"
       } else {
           return "失败(无更新记录)"
       }
   } catch {
       return "失败(检查更新错误)"
   }
}

function Run-WindowsUpdate {
   try {
       Write-Host ">>> 执行 Windows 更新..."
       UsoClient StartScan
       UsoClient StartDownload
       UsoClient StartInstall
       Start-Sleep -Seconds 30
       return $true
   } catch {
       return $false
   }
}

# 主循环 - 检查并更新
for ($i = 1; $i -le $RetryCount; $i++) {
   $UpdateStatus = Get-WindowsUpdateStatus
   if ($UpdateStatus -like "成功*") {
       break  # 成功则退出循环
   } else {
       Write-Host "第 $i 次检查失败，执行更新..."
       Run-WindowsUpdate | Out-Null
       Start-Sleep -Seconds 60

       # 再次检查
       $UpdateStatus = Get-WindowsUpdateStatus
       if ($UpdateStatus -notlike "成功*") {
           Write-Host ">>> 更新失败，清理缓存并重启 Windows Update 服务..."
           Clear-UpdateCache
           Try {
               Restart-Service -Name wuauserv -Force -ErrorAction SilentlyContinue
               Write-Host ">>> Windows Update 服务已重启"
           } Catch {
               Write-Host "重启 Windows Update 服务时出错: $_"
           }
       }
   }
}

# 最终状态检查
$UpdateStatus = Get-WindowsUpdateStatus

# 记录日志
try {
   $LogLine = "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') - $Hostname : $UpdateStatus"
   Add-Content -Path $SharedFile -Value $LogLine -Encoding UTF8
   Write-Host ">>> 结果已记录到 $SharedFile"
} catch {
   Write-Host "记录日志失败: $_"
}
