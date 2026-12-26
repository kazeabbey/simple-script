@if (@CodeSection == @Batch) @then
@echo off
title PC INFO (Universal Win10/Win11 Native)
setlocal
cscript //nologo //E:JScript "%~f0"
echo.
pause
exit /b
@end

// ============================================================================
// EMBEDDED JSCRIPT ENGINE (100% Native COM/WMI on Windows 10 & Windows 11)
// ============================================================================
var fso   = new ActiveXObject("Scripting.FileSystemObject");
var shell = new ActiveXObject("WScript.Shell");
var wmi   = GetObject("winmgmts:\\\\.\\root\\cimv2");

function safeReg(path) {
    try { return shell.RegRead(path); } catch (e) { return ""; }
}

function trimStr(str) {
    return String(str || "").replace(/^\s+|\s+$/g, "");
}

function padRight(str, len) {
    str = String(str || "");
    while (str.length < len) str += " ";
    return str;
}

function vbArrayToList(vbArr) {
    try { return vbArr ? new VBArray(vbArr).toArray() : []; } catch (e) { return []; }
}

function toGB(bytes, decimals) {
    if (!bytes) return "0";
    var val = parseFloat(bytes) / 1073741824; // 1024^3
    return decimals ? val.toFixed(decimals) : String(Math.round(val));
}

function formatTable(headers, rows) {
    var widths = [], lines = [];
    for (var c = 0; c < headers.length; c++) {
        widths[c] = headers[c].length;
        for (var r = 0; r < rows.length; r++) {
            if (String(rows[r][c]).length > widths[c]) widths[c] = String(rows[r][c]).length;
        }
    }
    var hLine = "", sLine = "";
    for (var c = 0; c < headers.length; c++) {
        hLine += padRight(headers[c], widths[c] + 2);
        sLine += padRight(new Array(headers[c].length + 1).join("-"), widths[c] + 2);
    }
    lines.push(trimStr(hLine), trimStr(sLine));
    for (var r = 0; r < rows.length; r++) {
        var rLine = "";
        for (var c = 0; c < headers.length; c++) rLine += padRight(rows[r][c], widths[c] + 2);
        lines.push(trimStr(rLine));
    }
    return lines;
}

function getAdapterPriority(alias, desc) {
    var t = (String(alias || "") + " " + String(desc || "")).toLowerCase();
    if (/wi-?fi|wireless|wlan|802\.11/.test(t)) return 1;
    if (/ethernet|lan|gigabit|pcie|realtek|intel\(r\) i2|usb/.test(t)) return 0;
    return 2;
}

// 1. SYSTEM, BIOS & COMPUTER INFO
var vendor = "N/A", model = "N/A", version = "N/A", serial = "N/A", hostname = "N/A";
var eProd = new Enumerator(wmi.ExecQuery("SELECT Vendor, Name, Version FROM Win32_ComputerSystemProduct"));
if (!eProd.atEnd()) {
    var p = eProd.item();
    vendor = trimStr(p.Vendor) || "N/A"; model = trimStr(p.Name) || "N/A"; version = trimStr(p.Version) || "N/A";
}
var eBios = new Enumerator(wmi.ExecQuery("SELECT SerialNumber FROM Win32_BIOS"));
if (!eBios.atEnd()) serial = trimStr(eBios.item().SerialNumber) || "N/A";

var eSys = new Enumerator(wmi.ExecQuery("SELECT Name FROM Win32_ComputerSystem"));
if (!eSys.atEnd()) hostname = trimStr(eSys.item().Name) || "N/A";

// 2. WINDOWS VERSION & REGION
var edition = "N/A", osVer = "N/A", buildNum = "N/A", arch = "N/A";
var eOS = new Enumerator(wmi.ExecQuery("SELECT Caption, Version, BuildNumber, OSArchitecture FROM Win32_OperatingSystem"));
if (!eOS.atEnd()) {
    var os = eOS.item();
    edition = trimStr(os.Caption) || "N/A"; osVer = trimStr(os.Version) || "N/A";
    buildNum = trimStr(os.BuildNumber) || "N/A"; arch = trimStr(os.OSArchitecture) || "N/A";
}
var regBase = "HKLM\\SOFTWARE\\Microsoft\\Windows NT\\CurrentVersion\\";
var dispVer = safeReg(regBase + "DisplayVersion") || safeReg(regBase + "ReleaseId") || "N/A";
var langReg = safeReg("HKCU\\Control Panel\\International\\LocaleName") || "Unknown";

// 3. PROCESSOR & MEMORY
var cpuList = [];
for (var eCpu = new Enumerator(wmi.ExecQuery("SELECT Name FROM Win32_Processor")); !eCpu.atEnd(); eCpu.moveNext()) {
    var cName = trimStr(eCpu.item().Name);
    if (cName) cpuList.push(cName);
}

var ramMap = { 20: "DDR", 21: "DDR2", 24: "DDR3", 26: "DDR4", 30: "LPDDR4", 34: "DDR5", 35: "LPDDR5" };
var totalBytes = 0, ddrTypes = [], ddrSeen = {};
for (var eRam = new Enumerator(wmi.ExecQuery("SELECT Capacity, SMBIOSMemoryType FROM Win32_PhysicalMemory")); !eRam.atEnd(); eRam.moveNext()) {
    var stick = eRam.item();
    if (stick.Capacity) totalBytes += parseFloat(stick.Capacity);
    var tLabel = ramMap[parseInt(stick.SMBIOSMemoryType, 10)] || "Unknown";
    if (!ddrSeen[tLabel]) { ddrSeen[tLabel] = true; ddrTypes.push(tLabel); }
}
var ramSummary = toGB(totalBytes, 2) + " GB (" + (ddrTypes.join("/") || "Unknown") + ")";

// 4. STORAGE (PHYSICAL DISKS + COMPACT FREE SPACE)
var diskRows = [];
try {
    var wmiStorage = GetObject("winmgmts:\\\\.\\root\\microsoft\\windows\\storage");
    for (var eDisk = new Enumerator(wmiStorage.ExecQuery("SELECT FriendlyName, Size, MediaType, BusType FROM MSFT_PhysicalDisk")); !eDisk.atEnd(); eDisk.moveNext()) {
        var d = eDisk.item();
        var dType = d.BusType == 17 ? "SSD NVMe" : (d.MediaType == 4 ? "SSD" : (d.MediaType == 3 ? "HDD" : "Unknown"));
        diskRows.push([trimStr(d.FriendlyName) || "Unknown Drive", toGB(d.Size, 0) + " GB", dType]);
    }
} catch (err) {
    for (var eDF = new Enumerator(wmi.ExecQuery("SELECT Model, Size, InterfaceType FROM Win32_DiskDrive")); !eDF.atEnd(); eDF.moveNext()) {
        var df = eDF.item();
        diskRows.push([trimStr(df.Model), toGB(df.Size, 0) + " GB", trimStr(df.InterfaceType)]);
    }
}

var volList = [];
for (var eVol = new Enumerator(wmi.ExecQuery("SELECT DeviceID, Size, FreeSpace FROM Win32_LogicalDisk WHERE DriveType = 3")); !eVol.atEnd(); eVol.moveNext()) {
    var v = eVol.item();
    var tot = parseFloat(v.Size || 0), free = parseFloat(v.FreeSpace || 0);
    var pct = tot > 0 ? Math.round((free / tot) * 100) + "%" : "0%";
    volList.push(trimStr(v.DeviceID) + " " + toGB(free, 1) + "/" + toGB(tot, 1) + " GB (" + pct + ")");
}

// 5. NETWORK ADAPTERS
var primaryDnsSuffix = trimStr(
    safeReg("HKLM\\SYSTEM\\CurrentControlSet\\Services\\Tcpip\\Parameters\\NV Domain") ||
    safeReg("HKLM\\SYSTEM\\CurrentControlSet\\Services\\Tcpip\\Parameters\\Domain")
) || "None";

var nicAliasMap = {};
for (var eNic = new Enumerator(wmi.ExecQuery("SELECT Index, NetConnectionID FROM Win32_NetworkAdapter WHERE NetConnectionID IS NOT NULL")); !eNic.atEnd(); eNic.moveNext()) {
    var n = eNic.item();
    nicAliasMap[String(n.Index)] = trimStr(n.NetConnectionID);
}

var nets = [];
var cfgQuery = "SELECT Index, Description, IPAddress, IPSubnet, DefaultIPGateway, MACAddress, DHCPEnabled, DHCPServer, DNSServerSearchOrder FROM Win32_NetworkAdapterConfiguration WHERE IPEnabled = True";
for (var eCfg = new Enumerator(wmi.ExecQuery(cfgQuery)); !eCfg.atEnd(); eCfg.moveNext()) {
    var cfg = eCfg.item();
    var ipArr = vbArrayToList(cfg.IPAddress), subArr = vbArrayToList(cfg.IPSubnet);
    var ipv4List = [], subnetList = [];
    for (var i = 0; i < ipArr.length; i++) {
        if (ipArr[i].indexOf(".") !== -1 && ipArr[i].indexOf(":") === -1) {
            ipv4List.push(ipArr[i]);
            if (subArr[i]) subnetList.push(subArr[i]);
        }
    }
    if (ipv4List.length > 0) {
        var descText = trimStr(cfg.Description);
        var alias = nicAliasMap[String(cfg.Index)] || descText || "Adapter";
        nets.push({
            Priority: getAdapterPriority(alias, descText),
            Adapter: alias,
            IPv4Address: ipv4List.join(", "),
            SubnetMask: subnetList.join(", ") || "N/A",
            DefaultGateway: vbArrayToList(cfg.DefaultIPGateway).join(", ") || "N/A",
            DHCPServer: cfg.DHCPEnabled ? (trimStr(cfg.DHCPServer) || "Enabled (N/A)") : "Disabled (Static)",
            DNSServers: vbArrayToList(cfg.DNSServerSearchOrder).join(", ") || "N/A",
            MACAddress: trimStr(cfg.MACAddress) || "N/A"
        });
    }
}
nets.sort(function (a, b) {
    return a.Priority !== b.Priority ? a.Priority - b.Priority : a.Adapter.toLowerCase().localeCompare(b.Adapter.toLowerCase());
});

// 6. FORMAT OUTPUT & SAVE TO DESKTOP
var out = [
    "=== PC INFO ===",
    "Vendor       : " + vendor,
    "Model        : " + model,
    "Version      : " + version,
    "SerialNumber : " + serial,
    "Hostname     : " + hostname,
    "",
    "=== WINDOWS VERSION ===",
    "Edition        : " + edition,
    "DisplayVersion : " + dispVer,
    "Version        : " + osVer,
    "BuildNumber    : " + buildNum,
    "Architecture   : " + arch,
    "LanguageRegion : " + langReg,
    "",
    "=== HARDWARE ===",
    "Processor  : " + (cpuList.join(", ") || "N/A"),
    "MemoryRAM  : " + ramSummary,
    "",
    "=== PHYSICAL STORAGE ==="
];

out = out.concat(diskRows.length ? formatTable(["Model", "Capacity", "Type"], diskRows) : ["No physical disks detected."]);
out.push("Free Space : " + (volList.length ? volList.join(", ") : "N/A"));

out.push("", "=== NETWORK ADAPTERS ===", "Primary DNS Suffix : " + primaryDnsSuffix, "");
if (nets.length === 0) {
    out.push("No active IPv4 network adapters detected.");
} else {
    for (var i = 0; i < nets.length; i++) {
        out.push(
            "[" + nets[i].Adapter + "]",
            "  IPv4 Address    : " + nets[i].IPv4Address,
            "  Subnet Mask     : " + nets[i].SubnetMask,
            "  Default Gateway : " + nets[i].DefaultGateway,
            "  DHCP Server     : " + nets[i].DHCPServer,
            "  DNS Servers     : " + nets[i].DNSServers,
            "  MAC Address     : " + nets[i].MACAddress
        );
        if (i < nets.length - 1) out.push("");
    }
}

var finalReport = out.join("\r\n");
WScript.Echo(finalReport);

var filePath = shell.SpecialFolders("Desktop") + "\\PC-INFO-" + hostname + ".txt";
var fileObj = fso.CreateTextFile(filePath, true, false);
fileObj.Write(finalReport);
fileObj.Close();

WScript.Echo("\r\n========================================================");
WScript.Echo("File saved to: " + filePath);
WScript.Echo("========================================================");
