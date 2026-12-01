# Lenovo 游戏本省电自检（图形界面）
# 只改电源设置、屏幕刷新率/亮度、浏览器显卡偏好、开机自启开关和 Lenovo 性能模式；
# 不删除、不修改任何个人文件。每项修改前把原值记到同目录 backup.json，可随时单独恢复。

$ErrorActionPreference = 'SilentlyContinue'
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
trap { [void][System.Windows.MessageBox]::Show("脚本出错：$($_.Exception.Message)`n位置：第 $($_.InvocationInfo.ScriptLineNumber) 行`n请截图发给 Claude。", '省电自检'); exit }
$Here = Split-Path -Parent $MyInvocation.MyCommand.Path
$BackupFile = Join-Path $Here 'backup.json'
$DoneFile = Join-Path $Here 'done.json'
$GpuKey = 'HKCU:\Software\Microsoft\DirectX\UserGpuPreferences'

Add-Type @"
using System; using System.Runtime.InteropServices;
public class Disp {
  [StructLayout(LayoutKind.Sequential, CharSet=CharSet.Unicode)]
  public struct DEVMODE {
    [MarshalAs(UnmanagedType.ByValTStr, SizeConst=32)] public string dmDeviceName;
    public short dmSpecVersion; public short dmDriverVersion; public short dmSize; public short dmDriverExtra;
    public int dmFields; public int dmPositionX; public int dmPositionY; public int dmDisplayOrientation; public int dmDisplayFixedOutput;
    public short dmColor; public short dmDuplex; public short dmYResolution; public short dmTTOption; public short dmCollate;
    [MarshalAs(UnmanagedType.ByValTStr, SizeConst=32)] public string dmFormName;
    public short dmLogPixels; public int dmBitsPerPel; public int dmPelsWidth; public int dmPelsHeight; public int dmDisplayFlags;
    public int dmDisplayFrequency; public int dmICMMethod; public int dmICMIntent; public int dmMediaType; public int dmDitherType;
    public int dmReserved1; public int dmReserved2; public int dmPanningWidth; public int dmPanningHeight;
  }
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] static extern bool EnumDisplaySettings(string dev, int mode, ref DEVMODE dm);
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] static extern int ChangeDisplaySettings(ref DEVMODE dm, int flags);
  public static int Get(){ DEVMODE d = new DEVMODE(); d.dmSize = (short)Marshal.SizeOf(d); EnumDisplaySettings(null, -1, ref d); return d.dmDisplayFrequency; }
  public static int Set(int hz){
    DEVMODE d = new DEVMODE(); d.dmSize = (short)Marshal.SizeOf(d);
    if(!EnumDisplaySettings(null, -1, ref d)) return -99;
    d.dmDisplayFrequency = hz; d.dmFields = 0x400000;
    int r = ChangeDisplaySettings(ref d, 2); if(r != 0) return r;
    return ChangeDisplaySettings(ref d, 1);
  }
}
"@

# ---------------- 工具 ----------------
function Q-DC($sub, $set){
  $o = (powercfg /query SCHEME_CURRENT $sub $set) -join "`n"
  $m = [regex]::Matches($o, '0x[0-9a-fA-F]{8}')
  if($m.Count -ge 2){ return [Convert]::ToInt32($m[$m.Count-1].Value,16) }
  return $null
}
function Get-DC($sub, $set){
  $v = Q-DC $sub $set
  if($v -eq $null){ powercfg -attributes $sub $set -ATTRIB_HIDE | Out-Null; $v = Q-DC $sub $set }
  return $v
}
function Set-DC($sub, $set, $v){ powercfg /setdcvalueindex SCHEME_CURRENT $sub $set $v | Out-Null; powercfg /setactive SCHEME_CURRENT | Out-Null }
function Load-Json($f){ $h=@{}; if(Test-Path $f){ $o = Get-Content $f -Raw -Encoding UTF8 | ConvertFrom-Json; foreach($p in $o.PSObject.Properties){ $h[$p.Name]=$p.Value } }; return $h }
function Save-Json($f, $h){ $h | ConvertTo-Json -Depth 6 | Set-Content $f -Encoding UTF8 }
function GameZone { Get-CimInstance -Namespace root\WMI -ClassName LENOVO_GAMEZONE_DATA -ErrorAction Stop }
function Get-FanMode { try { [int](Invoke-CimMethod -InputObject (GameZone) -MethodName GetSmartFanMode -ErrorAction Stop).Data } catch { $null } }
function Set-FanMode($m){ Invoke-CimMethod -InputObject (GameZone) -MethodName SetSmartFanMode -Arguments @{Data=[uint32]$m} -ErrorAction Stop | Out-Null }
function Get-Bright { (Get-CimInstance -Namespace root\wmi -ClassName WmiMonitorBrightness | Select-Object -First 1).CurrentBrightness }
function Set-Bright($v){ $m = Get-CimInstance -Namespace root\wmi -ClassName WmiMonitorBrightnessMethods | Select-Object -First 1; Invoke-CimMethod -InputObject $m -MethodName WmiSetBrightness -Arguments @{Timeout=[uint32]1; Brightness=[byte]$v} -ErrorAction Stop | Out-Null }
$Browsers = @(
  "$env:ProgramFiles\Google\Chrome\Application\chrome.exe",
  "${env:ProgramFiles(x86)}\Google\Chrome\Application\chrome.exe",
  "$env:LOCALAPPDATA\Google\Chrome\Application\chrome.exe",
  "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe",
  "${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe",
  "$env:ProgramFiles\Mozilla Firefox\firefox.exe"
) | Where-Object { Test-Path $_ }
function Get-BrPref($b){ (Get-ItemProperty -Path $GpuKey -Name $b).$b }
$RunMap = @(
  @{Run='HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'; Ap='HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run'},
  @{Run='HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run'; Ap='HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run'},
  @{Run='HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Run'; Ap='HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run32'}
)
$UsbSub = '2a737441-1930-4402-8d77-b2bebba308a3'; $UsbSet = '48e6b7a6-50f5-4782-a5d4-53bb8f07e226'
$IdxKey = 'HKLM:\SOFTWARE\Microsoft\Windows Search\Gather\Windows\SystemIndex'
$GamePat = '\\steam\.exe|lghub|epicgameslauncher|battle\.net|eadesktop|origin\.exe|upc\.exe|galaxyclient|razer|overwolf|wallpaper32|wallpaper64'
function Get-GameStartups {
  foreach($m in $RunMap){
    $p = Get-ItemProperty $m.Run; if(-not $p){ continue }
    foreach($prop in $p.PSObject.Properties){
      if($prop.Name -in 'PSPath','PSParentPath','PSChildName','PSDrive','PSProvider'){ continue }
      if(("$($prop.Name) $($prop.Value)") -match $GamePat){
        $ap = (Get-ItemProperty $m.Ap -Name $prop.Name).($prop.Name)
        [pscustomobject]@{ Name=$prop.Name; Ap=$m.Ap; On=((-not $ap) -or (($ap[0] % 2) -eq 0)); Old=$(if($ap){[Convert]::ToBase64String([byte[]]$ap)}else{''}) }
      }
    }
  }
}
function Res($state, $now){ @{State=$state; Now=$now} }   # ok / bad / na（不适用） / manual（需手动确认）

# ---------------- 省电项目 ----------------
$Items = @(
 @{ Id='gpu'; Title='显卡模式'; Target='混合模式 Hybrid（打游戏时可切独显直连）';
    Check={ if(Get-CimInstance Win32_VideoController | Where-Object { $_.Name -match 'Intel' -and $_.Status -eq 'OK' }){ Res ok '混合模式，Intel 核显在工作' } else { Res bad '看不到 Intel 核显，可能是独显直连' } };
    Manual='Lenovo Vantage（或 Legion Toolkit）> GPU Working Mode > Hybrid，按提示重启。需要重启，所以不自动改。' },

 @{ Id='dgpu'; Title='独显（RTX）是否被程序唤醒'; Target='上网时没有程序占用独显，让它休眠';
    Check={ $mem = (Get-Counter '\GPU Process Memory(*)\Dedicated Usage').CounterSamples
            $d = $mem | Group-Object { ($_.InstanceName -split '_phys')[0] -replace '^pid_\d+_','' } |
                 ForEach-Object { [pscustomobject]@{ Sum=($_.Group | Measure-Object CookedValue -Sum).Sum; G=$_.Group } } | Sort-Object Sum -Descending | Select-Object -First 1
            if(-not $d -or $d.Sum -lt 50MB){ return (Res ok '没有程序占用，独显可以休眠') }
            $n = $d.G | Where-Object { $_.CookedValue -gt 0 } | ForEach-Object { $p = Get-Process -Id ([int](($_.InstanceName -split '_')[1])); if($p){$p.ProcessName} } | Sort-Object -Unique |
                 Where-Object { $_ -notin 'csrss','dwm','System','explorer','TextInputHost','svchost','Idle','ShellExperienceHost','StartMenuExperienceHost','SearchHost' }
            if(-not $n){ Res ok '只有系统进程，正常' } else { Res bad ('正在占用：' + ($n -join '、')) } };
    Manual='不用的程序彻底退出（托盘图标右键 > Exit），尤其是 Steam、G HUB 这类游戏/灯光软件。退出后点"重新检测"。' },

 @{ Id='fan'; Title='Lenovo 性能模式'; Target='上网用"安静"；打游戏再按 Fn+Q 切"性能"';
    Check={ $m = Get-FanMode; $n=@{1='安静';2='均衡';3='性能';224='自定义';255='自定义'}
            if($m -eq $null){ Res na '读不到（看电源键灯：蓝=安静）' } elseif($m -eq 1){ Res ok '安静' } else { Res bad ($n[$m] + '模式') } };
    Change='切到安静模式，等于按 Fn+Q 到电源键灯变蓝';
    Backup={ Get-FanMode }; Fix={ Set-FanMode 1 }; Restore={ param($o) if([int]$o -in 1,2,3,224,255){ Set-FanMode ([int]$o) } else { throw "备份的模式值 $o 无效，未修改" } } },

 @{ Id='browser'; Title='浏览器用 Intel 核显'; Target='Chrome / Edge 设为"节能"（核显足够看网页、视频）';
    Check={ if(-not $Browsers){ return (Res na '没找到 Chrome / Edge / Firefox') }
            $bad = $Browsers | Where-Object { (Get-BrPref $_) -notmatch 'GpuPreference=1' }
            if($bad){ Res bad ('未设置：' + (($bad | ForEach-Object { Split-Path $_ -Leaf }) -join '、')) } else { Res ok '已设为节能' } };
    Change='在 Windows 图形设置里把浏览器设为"节能"（重开浏览器生效）';
    Backup={ $h=@{}; foreach($b in $Browsers){ $v = Get-BrPref $b; $h[$b] = $(if($v){$v}else{''}) }; $h };
    Fix={ if(-not (Test-Path $GpuKey)){ New-Item -Path $GpuKey -Force | Out-Null }; foreach($b in $Browsers){ Set-ItemProperty -Path $GpuKey -Name $b -Value 'GpuPreference=1;' } };
    Restore={ param($o) foreach($p in $o.PSObject.Properties){ if($p.Value){ Set-ItemProperty -Path $GpuKey -Name $p.Name -Value $p.Value } else { Remove-ItemProperty -Path $GpuKey -Name $p.Name } } } },

 @{ Id='hz'; Title='屏幕刷新率'; Target='用电池 60 Hz；插电玩游戏再用高刷';
    Check={ $hz = [Disp]::Get(); if($hz -le 1){ Res na '读不到' } elseif($hz -le 60){ Res ok "$hz Hz" } else { Res bad "$hz Hz" } };
    Change='主屏改为 60 Hz（插电也是 60 Hz，想要高刷点"恢复"）';
    Backup={ [Disp]::Get() }; Fix={ $r = [Disp]::Set(60); if($r -ne 0){ throw "显示设置返回代码 $r" } }; Restore={ param($o) if([int]$o -lt 30){ throw "备份的刷新率 $o 无效，未修改" }; $r = [Disp]::Set([int]$o); if($r -ne 0){ throw "显示设置返回代码 $r" } } },

 @{ Id='bright'; Title='屏幕亮度'; Target='40–60%（再暗更省电，但伤眼，不算最优）';
    Check={ $b = Get-Bright; if($b -eq $null){ Res na '读不到' } elseif($b -le 60){ Res ok "$b%" } else { Res bad "$b%" } };
    Change='亮度调到 50%';
    Backup={ Get-Bright }; Fix={ Set-Bright 50 }; Restore={ param($o) if([int]$o -lt 1 -or [int]$o -gt 100){ throw "备份的亮度 $o 无效，未修改" }; Set-Bright ([int]$o) } },

 @{ Id='turbo'; Title='用电池时 CPU 睿频'; Target='关闭（上网够用，降温最明显；插电不受影响）';
    Check={ $v = Get-DC SUB_PROCESSOR PERFBOOSTMODE; if($v -eq $null){ Res na '读不到' } elseif($v -eq 0){ Res ok '已关闭' } else { Res bad '开启' } };
    Change='电池模式下禁用 CPU 睿频';
    Backup={ Get-DC SUB_PROCESSOR PERFBOOSTMODE }; Fix={ Set-DC SUB_PROCESSOR PERFBOOSTMODE 0 }; Restore={ param($o) Set-DC SUB_PROCESSOR PERFBOOSTMODE $o } },

 @{ Id='saver'; Title='节能模式（Energy saver）'; Target='一拔电就自动开启';
    Check={ $v = Get-DC SUB_ENERGYSAVER ESBATTTHRESHOLD; if($v -eq $null){ Res na '读不到' } elseif($v -ge 100){ Res ok '拔电即开' } else { Res bad "电量低于 $v% 才开" } };
    Change='拔电就开节能模式（屏幕略暗、后台同步变慢）';
    Backup={ Get-DC SUB_ENERGYSAVER ESBATTTHRESHOLD }; Fix={ Set-DC SUB_ENERGYSAVER ESBATTTHRESHOLD 100 }; Restore={ param($o) Set-DC SUB_ENERGYSAVER ESBATTTHRESHOLD $o } },

 @{ Id='idle'; Title='用电池时自动关屏 / 睡眠'; Target='关屏 5 分钟内，睡眠 15 分钟内';
    Check={ $a = Get-DC SUB_VIDEO VIDEOIDLE; $b = Get-DC SUB_SLEEP STANDBYIDLE
            $t = ("关屏 {0}，睡眠 {1}" -f $(if($a){"$([math]::Round($a/60)) 分钟"}else{'从不'}), $(if($b){"$([math]::Round($b/60)) 分钟"}else{'从不'}))
            if($a -gt 0 -and $a -le 300 -and $b -gt 0 -and $b -le 900){ Res ok $t } else { Res bad $t } };
    Change='电池模式下：3 分钟关屏，10 分钟睡眠';
    Backup={ @((Get-DC SUB_VIDEO VIDEOIDLE),(Get-DC SUB_SLEEP STANDBYIDLE)) };
    Fix={ Set-DC SUB_VIDEO VIDEOIDLE 180; Set-DC SUB_SLEEP STANDBYIDLE 600 };
    Restore={ param($o) Set-DC SUB_VIDEO VIDEOIDLE $o[0]; Set-DC SUB_SLEEP STANDBYIDLE $o[1] } },

 @{ Id='lid'; Title='用电池时合盖'; Target='休眠（放包里不耗电、不发烫）';
    Check={ if((Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Power').HibernateEnabled -ne 1){ return (Res na '系统没开休眠功能，此项不适用') }
            $v = Get-DC SUB_BUTTONS LIDACTION; $n=@{0='不做任何事';1='睡眠';2='休眠';3='关机'}
            if($v -ge 2){ Res ok $n[$v] } else { Res bad $n[$v] } };
    Change='电池模式下合盖改为休眠（插电合盖不变）';
    Backup={ Get-DC SUB_BUTTONS LIDACTION }; Fix={ Set-DC SUB_BUTTONS LIDACTION 2 }; Restore={ param($o) Set-DC SUB_BUTTONS LIDACTION $o } },

 @{ Id='pcie'; Title='用电池时 PCIe 链路节能'; Target='最大节能（让独显、硬盘等空闲时进入低功耗）';
    Check={ $v = Get-DC SUB_PCIEXPRESS ASPM; $n=@{0='关闭';1='中等节能';2='最大节能'}
            if($v -eq $null){ Res na '读不到' } elseif($v -eq 2){ Res ok $n[$v] } else { Res bad $n[$v] } };
    Change='电池模式下把 PCI Express 链路状态电源管理设为"最大节能"（插电不变）';
    Backup={ Get-DC SUB_PCIEXPRESS ASPM }; Fix={ Set-DC SUB_PCIEXPRESS ASPM 2 }; Restore={ param($o) Set-DC SUB_PCIEXPRESS ASPM $o } },

 @{ Id='usbsus'; Title='用电池时 USB 选择性暂停'; Target='开启（空闲的 USB 设备自动休眠）';
    Check={ $v = Get-DC $UsbSub $UsbSet; if($v -eq $null){ Res na '读不到' } elseif($v -eq 1){ Res ok '已开启' } else { Res bad '关闭' } };
    Change='电池模式下开启 USB 选择性暂停（插电不变；如果拔电时某个 USB 设备偶尔断开，点"恢复"即可）';
    Backup={ Get-DC $UsbSub $UsbSet }; Fix={ Set-DC $UsbSub $UsbSet 1 }; Restore={ param($o) Set-DC $UsbSub $UsbSet $o } },

 @{ Id='index'; Title='搜索索引遵守电源模式'; Target='开启（用电池 / 节能时暂停建立索引）';
    Check={ $v = (Get-ItemProperty $IdxKey -Name RespectPowerModes).RespectPowerModes; if($v -eq 1){ Res ok '已开启' } else { Res bad '关闭（用电池时也会在后台建索引）' } };
    Change='Windows 搜索在用电池、节能模式时暂停建立索引（设置 > 隐私和安全性 > 搜索 Windows 里的同一个开关）';
    Backup={ $v = (Get-ItemProperty $IdxKey -Name RespectPowerModes).RespectPowerModes; $(if($v -eq $null){''}else{[int]$v}) };
    Fix={ Set-ItemProperty -Path $IdxKey -Name RespectPowerModes -Value 1 -Type DWord };
    Restore={ param($o) if("$o" -eq ''){ Remove-ItemProperty -Path $IdxKey -Name RespectPowerModes } else { Set-ItemProperty -Path $IdxKey -Name RespectPowerModes -Value ([int]$o) -Type DWord } } },

 @{ Id='cabc'; Title='根据内容调节亮度'; Target='"仅使用电池时"开启';
    Check={ Res manual '脚本检测不到，做完请勾选' };
    Manual='设置 > 系统 > 屏幕 > 亮度 展开 > 根据显示的内容更改亮度（Change brightness based on content）> 选"仅使用电池时 / On battery only"。' },

 @{ Id='bgapps'; Title='后台常驻的小程序'; Target='Phone Link、小组件等不用就关';
    Check={ $n = @(Get-Process PhoneExperienceHost, Widgets, WidgetService | Select-Object -ExpandProperty ProcessName -Unique)
            if($n.Count -eq 0){ Res ok '没有在运行' } else { Res bad ('在运行：' + ($n -join '、')) } };
    Manual='Phone Link：打开它 > 设置 > 关闭"开机时启动/与 Windows 一起启动"。小组件：任务栏右键 > 任务栏设置 > 关闭"小组件"。' },

 @{ Id='startup'; Title='游戏 / 灯光软件开机自启'; Target='不自启，要玩游戏时再打开';
    Check={ $on = @(Get-GameStartups | Where-Object On); if($on.Count -eq 0){ Res ok '没有' } else { Res bad ('会自启：' + (($on | ForEach-Object Name) -join '、')) } };
    Change='关闭这些程序的开机自启（和任务管理器里点"禁用"一样，程序本身不动）';
    Backup={ @(Get-GameStartups | Where-Object On | ForEach-Object { @{Ap=$_.Ap; Name=$_.Name; Old=$_.Old} }) };
    Fix={ foreach($x in @(Get-GameStartups | Where-Object On)){ if(-not (Test-Path $x.Ap)){ New-Item -Path $x.Ap -Force | Out-Null }; Set-ItemProperty -Path $x.Ap -Name $x.Name -Value ([byte[]](3,0,0,0,0,0,0,0,0,0,0,0)) -Type Binary } };
    Restore={ param($o) foreach($x in $o){ if($x.Old){ Set-ItemProperty -Path $x.Ap -Name $x.Name -Value ([Convert]::FromBase64String($x.Old)) -Type Binary } else { Remove-ItemProperty -Path $x.Ap -Name $x.Name } } } },

 @{ Id='mem'; Title='内存与重启'; Target='内存 85% 以下，几天重启一次';
    Check={ $os = Get-CimInstance Win32_OperatingSystem; $up = (Get-Date) - $os.LastBootUpTime
            $pct = [math]::Round(100*(1 - $os.FreePhysicalMemory/$os.TotalVisibleMemorySize))
            $t = "内存 $pct%，$($up.Days) 天 $($up.Hours) 小时没重启"
            if($pct -lt 85 -and $up.TotalDays -lt 3){ Res ok $t } else { Res bad $t } };
    Manual='开始菜单 > 电源 > Restart（合盖不算）。之后少开标签页；Chrome 设置 > Performance 打开 Memory saver。' },

 @{ Id='chrome'; Title='浏览器节能选项'; Target='Chrome Energy saver / Edge 效率模式打开';
    Check={ Res manual '脚本检测不到，做完请勾选' };
    Manual='Chrome：设置 > Performance > 打开 Energy saver 和 Memory saver。Edge：设置 > 系统和性能 > 效率模式。' },

 @{ Id='kb'; Title='键盘背光'; Target='关闭，或最低档';
    Check={ Res manual '脚本检测不到，做完请勾选' }; Manual='按 Fn+空格 切到关闭。' },

 @{ Id='usb'; Title='外设与蓝牙'; Target='不用的 USB 设备拔掉，不用蓝牙就关';
    Check={ Res manual '脚本检测不到，做完请勾选' }; Manual='拔掉外接硬盘、带灯的鼠标键盘接收器；设置 > 蓝牙 关闭。' },

 @{ Id='charge'; Title='插电时的电池养护'; Target='常插电就开"养护模式"（停在约 80%），关快充';
    Check={ Res manual '脚本检测不到，做完请勾选' }; Manual='Lenovo Vantage > 电源 > 打开 Conservation Mode，关闭 Rapid Charge。不省电，但能减少充电发热、保护电池。' }
)

# ---------------- 界面 ----------------
[xml]$xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        Title="游戏本省电自检" Width="820" Height="860" MinWidth="560" WindowStartupLocation="CenterScreen"
        Background="#F2EFEA" FontFamily="Microsoft YaHei UI" FontSize="14">
  <Window.Resources>
    <Style TargetType="Button">
      <Setter Property="Background" Value="#E9E4DD"/><Setter Property="Foreground" Value="#1F1B18"/>
      <Setter Property="Padding" Value="16,8"/><Setter Property="Margin" Value="8,0,0,0"/><Setter Property="Cursor" Value="Hand"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="Template"><Setter.Value>
        <ControlTemplate TargetType="Button">
          <Border Background="{TemplateBinding Background}" CornerRadius="8" Padding="{TemplateBinding Padding}">
            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
          </Border>
          <ControlTemplate.Triggers><Trigger Property="IsMouseOver" Value="True"><Setter Property="Opacity" Value="0.85"/></Trigger></ControlTemplate.Triggers>
        </ControlTemplate>
      </Setter.Value></Setter>
    </Style>
  </Window.Resources>
  <Grid>
    <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="*"/><RowDefinition Height="Auto"/></Grid.RowDefinitions>
    <Border Grid.Row="0" Background="#1F1B18" Padding="28,24,28,26">
      <StackPanel>
        <TextBlock Text="游戏本省电自检" Foreground="White" FontSize="26" FontWeight="Bold"/>
        <TextBlock Name="Summary" Foreground="#C9C2B8" Margin="0,6,0,18" TextWrapping="Wrap" Text="正在检测…"/>
        <Grid>
          <Border Background="#3A3430" CornerRadius="11" Height="22"/>
          <Grid Height="22">
            <Grid.ColumnDefinitions><ColumnDefinition Name="ColDone" Width="0*"/><ColumnDefinition Name="ColLeft" Width="100*"/></Grid.ColumnDefinitions>
            <Border Name="Bar" Grid.Column="0" Background="#4FB06B" CornerRadius="11"/>
          </Grid>
          <TextBlock Name="ProgText" HorizontalAlignment="Center" VerticalAlignment="Center" Foreground="White" FontWeight="Bold" FontSize="13"/>
        </Grid>
        <TextBlock Foreground="#8F877D" FontSize="12" Margin="0,8,0,0" TextWrapping="Wrap"
          Text="进度 = 已在最优状态的项目 / 可检查的项目。&quot;不适用&quot;的项目不计入。每项调整前都会问你，原设置会备份，可单独恢复。"/>
      </StackPanel>
    </Border>
    <ScrollViewer Grid.Row="1" VerticalScrollBarVisibility="Auto"><StackPanel Name="List" Margin="20,18,20,8"/></ScrollViewer>
    <Border Grid.Row="2" Background="White" BorderBrush="#DDD7CF" BorderThickness="0,1,0,0" Padding="20,12">
      <DockPanel LastChildFill="True">
        <Button Name="BtnRestore" DockPanel.Dock="Right" Content="全部恢复原设置"/>
        <Button Name="BtnRefresh" DockPanel.Dock="Right" Content="重新检测" Background="#1F1B18" Foreground="White"/>
        <TextBlock Name="Foot" VerticalAlignment="Center" Foreground="#6F675E" FontSize="12" TextWrapping="Wrap"/>
      </DockPanel>
    </Border>
  </Grid>
</Window>
'@
$win = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $xaml))
foreach($n in 'Summary','ColDone','ColLeft','Bar','ProgText','List','BtnRestore','BtnRefresh','Foot'){ Set-Variable -Name $n -Value $win.FindName($n) -Scope Script }

$conv = New-Object Windows.Media.BrushConverter
function Brush($h){ $conv.ConvertFromString($h) }
$Style = @{
  ok     = @{ C='#3E9A5A'; I=[char]0x2713; L='已最优' }
  bad    = @{ C='#D9822B'; I='!';          L='可改进' }
  na     = @{ C='#A39C93'; I=[char]0x2013; L='不适用' }
  manual = @{ C='#4A7FC1'; I='?';          L='需手动' }
}

function TB($text, $size, $color, $bold){
  $t = New-Object Windows.Controls.TextBlock
  $t.Text = $text; $t.FontSize = $size; $t.Foreground = (Brush $color); $t.TextWrapping = 'Wrap'
  if($bold){ $t.FontWeight = 'SemiBold' }
  return $t
}
function Btn($text, $tag, $primary){
  $b = New-Object Windows.Controls.Button
  $b.Content = $text; $b.Tag = $tag
  if($primary){ $b.Background = (Brush '#C8371E'); $b.Foreground = (Brush '#FFFFFF') }
  return $b
}

function New-Card($it, $r, $bk, $done){
  $st = $r.State
  if($st -eq 'manual' -and $done.ContainsKey($it.Id)){ $st = 'ok' }
  $s = $Style[$st]
  $card = New-Object Windows.Controls.Border
  $card.Background = (Brush '#FFFFFF'); $card.CornerRadius = 12; $card.Padding = '16,14'; $card.Margin = '0,0,0,10'
  $card.BorderBrush = (Brush '#E2DCD4'); $card.BorderThickness = 1
  $g = New-Object Windows.Controls.Grid
  foreach($w in @((New-Object Windows.GridLength 46), (New-Object Windows.GridLength 1,'Star'), [Windows.GridLength]::Auto)){
    $cd = New-Object Windows.Controls.ColumnDefinition; $cd.Width = $w; $g.ColumnDefinitions.Add($cd) }

  $dot = New-Object Windows.Controls.Border
  $dot.Width = 32; $dot.Height = 32; $dot.CornerRadius = 16; $dot.Background = (Brush $s.C); $dot.VerticalAlignment = 'Top'; $dot.HorizontalAlignment = 'Left'
  $dt = TB ([string]$s.I) 16 '#FFFFFF' $true; $dt.HorizontalAlignment = 'Center'; $dt.VerticalAlignment = 'Center'; $dot.Child = $dt
  [void]$g.Children.Add($dot)

  $sp = New-Object Windows.Controls.StackPanel
  $head = New-Object Windows.Controls.StackPanel; $head.Orientation = 'Horizontal'
  [void]$head.Children.Add((TB $it.Title 15.5 '#1F1B18' $true))
  $tag = New-Object Windows.Controls.Border; $tag.CornerRadius = 9; $tag.Padding = '8,1'; $tag.Margin = '10,2,0,0'; $tag.Background = (Brush $s.C); $tag.VerticalAlignment = 'Center'
  $tag.Child = (TB $s.L 11.5 '#FFFFFF' $true); [void]$head.Children.Add($tag)
  [void]$sp.Children.Add($head)
  $now = TB ('现在：' + $r.Now) 13.5 '#3A342F' $false; $now.Margin = '0,5,0,0'; [void]$sp.Children.Add($now)
  $tg = TB ('最优：' + $it.Target) 13 '#857D73' $false; $tg.Margin = '0,2,0,0'; [void]$sp.Children.Add($tg)
  if($it.Manual -and $r.State -ne 'ok'){
    $mt = TB ('怎么做：' + $it.Manual) 13 '#4A7FC1' $false; $mt.Margin = '0,6,0,0'; [void]$sp.Children.Add($mt)
  }
  [Windows.Controls.Grid]::SetColumn($sp, 1); [void]$g.Children.Add($sp)

  $bp = New-Object Windows.Controls.StackPanel; $bp.Orientation = 'Horizontal'; $bp.VerticalAlignment = 'Center'; $bp.Margin = '10,0,0,0'
  if($r.State -eq 'bad' -and $it.Fix){ $b = Btn '调整' $it.Id $true; $b.Add_Click({ param($s,$e) Do-Fix $s.Tag }); [void]$bp.Children.Add($b) }
  if($bk.ContainsKey($it.Id) -and $it.Restore){ $b = Btn '恢复' $it.Id $false; $b.Add_Click({ param($s,$e) Do-Restore $s.Tag }); [void]$bp.Children.Add($b) }
  if($r.State -eq 'manual'){
    $cb = New-Object Windows.Controls.CheckBox; $cb.Content = '我已做好'; $cb.Tag = $it.Id; $cb.VerticalAlignment = 'Center'; $cb.Margin = '8,0,0,0'
    $cb.IsChecked = $done.ContainsKey($it.Id)
    $cb.Add_Click({ param($s,$e) $d = Load-Json $DoneFile; if($s.IsChecked){ $d[$s.Tag] = $true } else { $d.Remove($s.Tag) }; Save-Json $DoneFile $d; Refresh-All })
    [void]$bp.Children.Add($cb)
  }
  [Windows.Controls.Grid]::SetColumn($bp, 2); [void]$g.Children.Add($bp)
  $card.Child = $g
  return $card
}

function Refresh-All {
  $ProgText.Text = '检测中…'
  $win.Dispatcher.Invoke([action]{}, [Windows.Threading.DispatcherPriority]::Render)
  $bk = Load-Json $BackupFile; $done = Load-Json $DoneFile
  $List.Children.Clear()
  $total = 0; $good = 0
  foreach($it in $Items){
    $r = try { & $it.Check } catch { Res na '检测出错' }
    if(-not $r){ $r = Res na '读不到' }
    if($r.State -ne 'na'){ $total++ }
    if($r.State -eq 'ok' -or ($r.State -eq 'manual' -and $done.ContainsKey($it.Id))){ $good++ }
    [void]$List.Children.Add((New-Card $it $r $bk $done))
  }
  $pct = $(if($total){ [math]::Round(100*$good/$total) } else { 0 })
  $ColDone.Width = New-Object Windows.GridLength ([double]$pct), 'Star'
  $ColLeft.Width = New-Object Windows.GridLength ([double](100-$pct)), 'Star'
  $Bar.Background = Brush $(if($pct -ge 80){'#4FB06B'}elseif($pct -ge 50){'#E0A23A'}else{'#D9622B'})
  $ProgText.Text = "已优化 $good / $total 项  ·  $pct%"

  $parts = @()
  $st = Get-CimInstance -Namespace root\wmi -ClassName BatteryStatus | Select-Object -First 1
  if($st){
    if($st.PowerOnline){ $parts += '插着电源' }
    else { $w = [math]::Round($st.DischargeRate/1000,1); $parts += "用电池中，当前耗电约 $w W（只上网理想 8–15 W）" }
  }
  $full = (Get-CimInstance -Namespace root\wmi -ClassName BatteryFullChargedCapacity | Select-Object -First 1).FullChargedCapacity
  $design = (Get-CimInstance -Namespace root\wmi -ClassName BatteryStaticData | Select-Object -First 1).DesignedCapacity
  if($full -and $design){ $parts += ("电池满电 {0:N0} Wh，健康 {1}%" -f ($full/1000), [math]::Round(100*$full/$design)) }
  $Summary.Text = ($parts -join '   ·   ')
  $Foot.Text = '检测时间 ' + (Get-Date -Format 'HH:mm:ss') + '。拔掉电源后点"重新检测"可以看到实时耗电。'
}

function Do-Fix($id){
  $it = $Items | Where-Object { $_.Id -eq $id } | Select-Object -First 1
  $extra = ''
  if($id -eq 'startup'){ $extra = "`n`n涉及：" + ((@(Get-GameStartups | Where-Object On) | ForEach-Object Name) -join '、') }
  if($id -eq 'browser'){ $extra = "`n`n涉及：" + (($Browsers | ForEach-Object { Split-Path $_ -Leaf }) -join '、') }
  $msg = "将会：$($it.Change)$extra`n`n原设置会先备份，随时可以点这一项的「恢复」改回来。`n`n允许调整吗？"
  if([Windows.MessageBox]::Show($win, $msg, "确认调整 · $($it.Title)", 'YesNo', 'Question') -ne 'Yes'){ return }
  try {
    $bk = Load-Json $BackupFile
    if(-not $bk.ContainsKey($id)){
      $old = & $it.Backup
      if($null -eq $old -or (($old -is [array]) -and ($old -contains $null))){
        [void][Windows.MessageBox]::Show($win, '读不到这一项原来的设置。为了保证以后能恢复，这一项不自动修改，请按「怎么做」手动调整。', '提示'); return
      }
      $bk[$id] = $old; Save-Json $BackupFile $bk
    }
    & $it.Fix
  } catch { [void][Windows.MessageBox]::Show($win, "没有改成功：$($_.Exception.Message)`n可以按「怎么做」手动调整。", '提示') }
  Refresh-All
}

function Do-Restore($id){
  $it = $Items | Where-Object { $_.Id -eq $id } | Select-Object -First 1
  if([Windows.MessageBox]::Show($win, "把「$($it.Title)」恢复到调整之前？", '确认恢复', 'YesNo', 'Question') -ne 'Yes'){ return }
  $bk = Load-Json $BackupFile
  if($null -eq $bk[$id]){ $bk.Remove($id); Save-Json $BackupFile $bk; [void][Windows.MessageBox]::Show($win, '这一项没有有效的备份，已跳过，没有做任何修改。', '提示'); Refresh-All; return }
  try { & $it.Restore $bk[$id]; $bk.Remove($id); Save-Json $BackupFile $bk }
  catch { [void][Windows.MessageBox]::Show($win, "恢复失败：$($_.Exception.Message)", '提示') }
  Refresh-All
}

$BtnRefresh.Add_Click({ Refresh-All })
$BtnRestore.Add_Click({
  $bk = Load-Json $BackupFile
  if($bk.Count -eq 0){ [void][Windows.MessageBox]::Show($win, '还没有调整过任何项目。', '提示'); return }
  if([Windows.MessageBox]::Show($win, "恢复全部 $($bk.Count) 项到调整之前？", '确认恢复', 'YesNo', 'Question') -ne 'Yes'){ return }
  foreach($it in $Items){ if($bk.ContainsKey($it.Id) -and $null -ne $bk[$it.Id]){ try { & $it.Restore $bk[$it.Id]; $bk.Remove($it.Id) } catch {} } }
  Save-Json $BackupFile $bk
  Refresh-All
})
$win.Add_ContentRendered({ Refresh-All })
[void]$win.ShowDialog()
