param(
  [int]$Port = 8081
)

$ErrorActionPreference = "Stop"

$RootDir = [System.IO.Path]::GetFullPath($PSScriptRoot)
$RootPrefix = $RootDir.TrimEnd('\') + '\'

$MimeTypes = @{
  ".html" = "text/html; charset=utf-8"
  ".css"  = "text/css; charset=utf-8"
  ".js"   = "application/javascript; charset=utf-8"
  ".json" = "application/json; charset=utf-8"
  ".svg"  = "image/svg+xml"
  ".png"  = "image/png"
  ".jpg"  = "image/jpeg"
  ".jpeg" = "image/jpeg"
  ".ico"  = "image/x-icon"
  ".txt"  = "text/plain; charset=utf-8"
}

$WorkerScript = {
  param(
    [System.Net.Sockets.TcpClient]$Client,
    [string]$RootDir,
    [string]$RootPrefix,
    [hashtable]$MimeTypes
  )

  function Send-HttpResponse {
    param(
      [System.IO.Stream]$Stream,
      [int]$StatusCode,
      [string]$StatusText,
      [string]$ContentType,
      [byte[]]$Body,
      [switch]$HeadOnly
    )

    $headerText = "HTTP/1.1 $StatusCode $StatusText`r`n" +
                  "Content-Type: $ContentType`r`n" +
                  "Content-Length: $($Body.Length)`r`n" +
                  "Cache-Control: no-cache`r`n" +
                  "Connection: close`r`n`r`n"
    $headerBytes = [System.Text.Encoding]::ASCII.GetBytes($headerText)
    $Stream.Write($headerBytes, 0, $headerBytes.Length)
    if (-not $HeadOnly -and $Body.Length -gt 0) {
      $Stream.Write($Body, 0, $Body.Length)
    }
    $Stream.Flush()
  }

  try {
    $Client.ReceiveTimeout = 3000
    $Client.SendTimeout = 3000
    $stream = $Client.GetStream()
    $reader = New-Object System.IO.StreamReader($stream, [System.Text.Encoding]::ASCII, $false, 1024, $true)
    $requestLine = $reader.ReadLine()
    if ([string]::IsNullOrWhiteSpace($requestLine)) {
      return
    }

    while ($true) {
      $line = $reader.ReadLine()
      if ([string]::IsNullOrEmpty($line)) { break }
    }

    $parts = $requestLine.Split(' ')
    if ($parts.Length -lt 2) {
      $err = [System.Text.Encoding]::UTF8.GetBytes("400 Bad Request")
      Send-HttpResponse -Stream $stream -StatusCode 400 -StatusText "Bad Request" -ContentType "text/plain; charset=utf-8" -Body $err
      return
    }

    $method = $parts[0].ToUpperInvariant()
    if ($method -ne "GET" -and $method -ne "HEAD") {
      $err = [System.Text.Encoding]::UTF8.GetBytes("405 Method Not Allowed")
      Send-HttpResponse -Stream $stream -StatusCode 405 -StatusText "Method Not Allowed" -ContentType "text/plain; charset=utf-8" -Body $err
      return
    }

    $rawTarget = $parts[1].Split('?')[0]
    $relPath = [System.Uri]::UnescapeDataString($rawTarget).TrimStart('/')
    if ([string]::IsNullOrWhiteSpace($relPath)) {
      $relPath = "index.html"
    }
    $relPath = $relPath.Replace('/', '\')

    $candidate = [System.IO.Path]::GetFullPath((Join-Path $RootDir $relPath))
    if (-not $candidate.StartsWith($RootPrefix, [System.StringComparison]::OrdinalIgnoreCase)) {
      $err = [System.Text.Encoding]::UTF8.GetBytes("403 Forbidden")
      Send-HttpResponse -Stream $stream -StatusCode 403 -StatusText "Forbidden" -ContentType "text/plain; charset=utf-8" -Body $err -HeadOnly:($method -eq "HEAD")
      return
    }

    if (Test-Path -LiteralPath $candidate -PathType Container) {
      $candidate = Join-Path $candidate "index.html"
    }

    if (-not (Test-Path -LiteralPath $candidate -PathType Leaf)) {
      $err = [System.Text.Encoding]::UTF8.GetBytes("404 Not Found")
      Send-HttpResponse -Stream $stream -StatusCode 404 -StatusText "Not Found" -ContentType "text/plain; charset=utf-8" -Body $err -HeadOnly:($method -eq "HEAD")
      return
    }

    $ext = [System.IO.Path]::GetExtension($candidate).ToLowerInvariant()
    $contentType = if ($MimeTypes.ContainsKey($ext)) { $MimeTypes[$ext] } else { "application/octet-stream" }
    $bytes = [System.IO.File]::ReadAllBytes($candidate)

    Send-HttpResponse -Stream $stream -StatusCode 200 -StatusText "OK" -ContentType $contentType -Body $bytes -HeadOnly:($method -eq "HEAD")
  } catch {
    # Ignore closed or timed-out client connections
  } finally {
    $Client.Close()
  }
}

$pool = [runspacefactory]::CreateRunspacePool(1, 8)
$pool.Open()
$activeJobs = New-Object System.Collections.Generic.List[object]

$listeners = @()
$v4 = [System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::Loopback, $Port)
$v4.Start()
$listeners += $v4

try {
  $v6 = [System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::IPv6Loopback, $Port)
  $v6.Start()
  $listeners += $v6
} catch {
  # IPv6 loopback optional
}

try {
  Write-Host "Serving $RootDir at http://localhost:$Port/ (Press Ctrl+C to stop)"

  while ($true) {
    $handled = $false
    foreach ($listener in $listeners) {
      while ($listener.Pending()) {
        $client = $listener.AcceptTcpClient()
        $ps = [powershell]::Create()
        $ps.RunspacePool = $pool
        $null = $ps.AddScript($WorkerScript).AddArgument($client).AddArgument($RootDir).AddArgument($RootPrefix).AddArgument($MimeTypes)
        $handle = $ps.BeginInvoke()
        $activeJobs.Add([pscustomobject]@{ PowerShell = $ps; Handle = $handle })
        $handled = $true
      }
    }

    for ($i = $activeJobs.Count - 1; $i -ge 0; $i--) {
      if ($activeJobs[$i].Handle.IsCompleted) {
        try { $activeJobs[$i].PowerShell.EndInvoke($activeJobs[$i].Handle) } catch {}
        $activeJobs[$i].PowerShell.Dispose()
        $activeJobs.RemoveAt($i)
      }
    }

    if (-not $handled) {
      Start-Sleep -Milliseconds 15
    }
  }
} finally {
  foreach ($job in $activeJobs) {
    try { $job.PowerShell.Stop() } catch {}
    $job.PowerShell.Dispose()
  }
  $pool.Close()
  $pool.Dispose()
  foreach ($listener in $listeners) {
    $listener.Stop()
  }
}
