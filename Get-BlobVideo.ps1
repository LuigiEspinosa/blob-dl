<#  Get-BlobVideo.ps1
    -------------------------------------------
    Usage example:

    .\Get-BlobVideo.ps1 `
      -M3U8 "https://api.exaple.com/.../1234.m3u8" `
      -Referer "https://exaple.com/.../" `
      -Index 1
      -CookiesTxt ".\cookies.txt"
#>

[CmdletBinding()]
param(
  [Parameter(Mandatory=$true)]
  [string]$M3U8,

  [Parameter(Mandatory=$true)]
  [string]$Referer,
  
  [int]$Index,

  [string]$CookiesTxt = "./cookies.txt",

  [string]$OutDir = "./videos/"
)

function Assert-HasYtDlp {
  if (-not (Get-Command yt-dlp -ErrorAction SilentlyContinue)) {
    Write-Error "yt-dlp not found. Install from https://github.com/yt-dlp/yt-dlp#installation and ensure it's in PATH."
    exit 1
  }
}

function Get-AuthArgs {
  if (-not (Test-Path -LiteralPath $CookiesTxt)) {
    Write-Error "cookies.txt not found at: $CookiesTxt"
    exit 1
  }

  return @("--cookies", $CookiesTxt)
}

function Add-HeaderArgs([string]$ref) {
  try {
    $u = [Uri]$ref
    $origin = "{0}://{1}" -f $u.Scheme, $u.Host
    return @("--referer",$ref,"--add-header","Origin: $origin")
  } catch {
    return @("--referer",$ref)
  }
}

function Get-ScrapedTitle([string]$ref) {
  if ([string]::IsNullOrWhiteSpace($ref)) { return $null }

  try {
    $resp = Invoke-WebRequest -Uri $ref -UseBasicParsing
  } catch {
    Write-Warning "Unable to fetch referer page for title scraping: $ref"
    return $null
  }

  # 1) Try the <title> tag
  # Use (?s) to let '.' match newlines and a non-greedy capture.
  if ($resp.Content -match '(?s)<title>\s*(?<title>.*?)\s*</title>') {
    $t = $matches['title']
    if ($t) { return $t.Trim() }
  }

  # 2) Fallback: Sometimes websites places the class/title on an <h1>
  if ($resp.Content -match '(?i)<h1[^>]*\btitle="(?<h1title>[^"]+)"') {
    $h1 = $matches['h1title']
    if ($h1) { return $h1.Trim() }
  }

  return $null
}

function Sanitize([string]$name) {
  if ([string]::IsNullOrWhiteSpace($name)) { return $name }
  $clean = $name -replace '[\\\/:*?"<>|]', ' '
  $clean = ($clean -replace '\s+', ' ').Trim()
  return $clean
}

Assert-HasYtDlp

# Default output template
$outTemplate = "%(title)s.%(ext)s"

# Try to scrape nicer title from Referer
$title = Get-ScrapedTitle $Referer
if ($title) {
    $title = Sanitize $title
    if ($title) {
        # Use plain ASCII to avoid encoding issues
        Write-Host "Using scraped title for output: $title"
        $outTemplate = "{0}. {1}.%(ext)s" -f $Index, $title
    }
}

$authArgs = Get-AuthArgs
$common = @(
    "--no-warnings",
    "--restrict-filenames",
    "-N", "8",
    "--concurrent-fragments", "8",
    "--retries", "10",
    "--throttled-rate", "100K",
    "--progress",
    "-o", (Join-Path $OutDir $outTemplate),
    "-f", "bv*+ba/b",
    "--merge-output-format", "mkv",
    "--remux-video", "mp4"
) + $authArgs

# Always download from the provided M3U8
$args = $common + (Add-HeaderArgs $Referer) + @($M3U8)
yt-dlp @args
exit $LASTEXITCODE
