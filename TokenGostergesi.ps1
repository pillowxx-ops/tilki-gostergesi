# Claude kullanım göstergesi
# Ekranın üstünde küçük, her zaman üstte duran bir gösterge.
# Veri, Claude Code durum satırının (DurumSatiri.ps1) kaydettiği canli.json dosyasından gelir.
# Bu veri Anthropic'in sunucusundan gelir; claude.ai ve Claude Code kullanımının toplamıdır.

Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase

$ErrorActionPreference = 'SilentlyContinue'
$ConfigPath = Join-Path $PSScriptRoot 'ayarlar.json'
$LivePath   = Join-Path $PSScriptRoot 'canli.json'

# ---------- Ayarlar ----------
$config = [pscustomobject]@{ Left = -1; Top = 4; Gizli = $false; CalismaKlasoru = (Split-Path $PSScriptRoot -Parent)
    Tokluk = 1.0; TokZaman = ''
    Enlem = 39.93; Boylam = 32.86 }   # sahnenin gün doğumu/batımı için konum (varsayılan: Ankara)
if (Test-Path $ConfigPath) {
    $saved = Get-Content $ConfigPath -Raw -Encoding UTF8 | ConvertFrom-Json
    foreach ($p in $saved.PSObject.Properties) {
        if ($config.PSObject.Properties[$p.Name]) { $config.$($p.Name) = $p.Value }
    }
}
function Save-Config { $config | ConvertTo-Json | Set-Content $ConfigPath -Encoding UTF8 }

# ---------- Canlı veri ----------
function ConvertTo-UtcTime($v) {
    if ($null -eq $v -or "$v" -eq '') { return $null }
    $n = 0.0
    if ([double]::TryParse("$v", [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$n)) {
        if ($n -gt 1e12) { $n = $n / 1000 }   # milisaniye ise saniyeye çevir
        return [DateTimeOffset]::FromUnixTimeSeconds([long]$n).UtcDateTime
    }
    if ($v -is [DateTime]) { return $v.ToUniversalTime() }
    ([DateTime]::Parse("$v", [Globalization.CultureInfo]::InvariantCulture)).ToUniversalTime()
}

function Get-LiveUsage {
    $result = @{ Session = $null; Weekly = $null; Age = $null }
    if (-not (Test-Path $LivePath)) { return $result }
    $live = Get-Content $LivePath -Raw -Encoding UTF8 | ConvertFrom-Json
    $rl = $live.veri.rate_limits
    if (-not $rl) { return $result }
    $saved = ConvertTo-UtcTime $live.kaydedildi
    if ($saved) { $result.Age = [DateTime]::UtcNow - $saved }

    foreach ($pair in @(@('Session', $rl.five_hour), @('Weekly', $rl.seven_day))) {
        $src = $pair[1]
        if (-not $src -or $null -eq $src.used_percentage) { continue }
        $reset = ConvertTo-UtcTime $src.resets_at
        if ($reset -and $reset -le [DateTime]::UtcNow) {
            # Kayıttan sonra pencere sıfırlanmış: limit tamamen dolu
            $result[$pair[0]] = @{ Remaining = 1.0; Reset = $null }
        } else {
            $result[$pair[0]] = @{ Remaining = [Math]::Max([double]0, 1.0 - ([double]$src.used_percentage / 100.0)); Reset = $reset }
        }
    }
    $result
}

function Format-Left($resetUtc) {
    if (-not $resetUtc) { return 'dolu' }
    $left = $resetUtc - [DateTime]::UtcNow
    if ($left.TotalSeconds -le 0) { return 'dolu' }
    if ($left.TotalDays -ge 1) { '{0}g {1}s' -f $left.Days, $left.Hours }
    else { '{0}s {1:00}dk' -f [int][Math]::Floor($left.TotalHours), $left.Minutes }
}

# ---------- Arayüz ----------
# Piksel yazı tipi: fonts\Monocraft.ttf (Minecraft tarzı; Idrees Hassan, SIL Open Font License; lisans: fonts\Monocraft-OFL.txt)
# Türkçe karakterlerin hepsini destekler. Dosya yoksa Segoe UI'a düşer.
$FontDir = Join-Path $PSScriptRoot 'fonts'
$PixelFont = if (Test-Path (Join-Path $FontDir 'Monocraft.ttf')) {
    New-Object Windows.Media.FontFamily ([Uri]($FontDir + '\')), './#Monocraft'
} else { New-Object Windows.Media.FontFamily 'Segoe UI Semibold' }
# Monocraft'ta bir yazı pikseli = 1/9 em. 12 DIP'te her yazı pikseli 4/3 DIP = %150 ölçekte tam 2 ekran pikseli olur,
# kenarlar keskin kalır. (18 DIP'te tilkinin pikselleriyle aynı boyda olur ama kutu çok genişler.)
$PixelFontSize = 12
$FontSizes = @{ Label = $PixelFontSize; Pct = $PixelFontSize; Reset = $PixelFontSize }
$BarWidth = 44
$Rows = @(
    @{ Key = 'Session'; Label = '5 SAATLİK' },
    @{ Key = 'Weekly';  Label = 'HAFTALIK' }
)

$rowXaml = ''
for ($i = 0; $i -lt $Rows.Count; $i++) {
    $rowXaml += @"
        <TextBlock Grid.Row="$i" Grid.Column="0" Text="$($Rows[$i].Label)" Foreground="#F1D9AE"
                   FontSize="$($FontSizes.Label)" VerticalAlignment="Center" Margin="0,0,6,0"/>
        <TextBlock x:Name="Pct$i" Grid.Row="$i" Grid.Column="1" Foreground="#FFF8E8"
                   FontSize="$($FontSizes.Pct)" TextAlignment="Right" VerticalAlignment="Center" Text="--"/>
        <!-- Piksel bar: 2 DIP koyu kenar, içi 6 DIP'lik bloklara bölünmüş (4 dolu + 2 boşluk), üstte ince ışık -->
        <Grid Grid.Row="$i" Grid.Column="2" Width="$BarWidth" Height="8" Margin="6,0,6,0" VerticalAlignment="Center"
              SnapsToDevicePixels="True">
          <Border Background="#3B2412"/>
          <Border Margin="2" Background="#5A3A1E"/>
          <Border x:Name="Fill$i" Margin="2" HorizontalAlignment="Left" Width="0" ClipToBounds="True">
            <Grid>
              <Rectangle Height="2" VerticalAlignment="Top" Fill="#40FFFFFF"/>
              <Rectangle>
                <Rectangle.Fill>
                  <DrawingBrush TileMode="Tile" Viewport="0,0,6,4" ViewportUnits="Absolute" Viewbox="0,0,6,4" ViewboxUnits="Absolute">
                    <DrawingBrush.Drawing>
                      <DrawingGroup>
                        <GeometryDrawing Brush="#00000000" Geometry="M0,0 H6 V4 H0 Z"/>
                        <GeometryDrawing Brush="#3B2412" Geometry="M4,0 H6 V4 H4 Z"/>
                      </DrawingGroup>
                    </DrawingBrush.Drawing>
                  </DrawingBrush>
                </Rectangle.Fill>
              </Rectangle>
            </Grid>
          </Border>
        </Grid>
        <TextBlock x:Name="Reset$i" Grid.Row="$i" Grid.Column="3" Foreground="#EBD3A8"
                   FontSize="$($FontSizes.Reset)" VerticalAlignment="Center" Text="--"/>

"@
}

[xml]$xaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        WindowStyle="None" AllowsTransparency="True" Background="Transparent"
        Topmost="True" ShowInTaskbar="False" ResizeMode="NoResize"
        SizeToContent="WidthAndHeight" Opacity="0" UseLayoutRounding="True" SnapsToDevicePixels="True">
  <StackPanel x:Name="Root" Margin="8,8,8,4">
    <!-- Kutu: arkada piksel orman manzarası (SceneImg, koddan çizilir), önde tilki ve ahşap tabela -->
    <Border x:Name="Box" Background="Transparent">
      <Border.Effect>
        <DropShadowEffect BlurRadius="8" ShadowDepth="2" Opacity="0.4" Color="Black"/>
      </Border.Effect>
      <Grid x:Name="BoxGrid">
      <StackPanel Orientation="Horizontal" VerticalAlignment="Top" Margin="8,4,8,6">
        <!-- Besleme düğmesi (tilkinin solunda): ahşap sandık -->
        <Border x:Name="FeedBtn" Width="32" Height="30" Margin="0,10,7,0" VerticalAlignment="Top"
                Background="#6B4220" BorderBrush="#2A180A" BorderThickness="2" Cursor="Hand">
          <Canvas x:Name="FeedIcon" Width="26" Height="24" Margin="-1" HorizontalAlignment="Center" VerticalAlignment="Center"
                  SnapsToDevicePixels="True" RenderOptions.EdgeMode="Aliased"/>
        </Border>
        <StackPanel x:Name="FoxStack" VerticalAlignment="Top" Margin="0,6,9,0">
          <Canvas x:Name="Mascot" Width="34" Height="34"
                  Background="Transparent" Cursor="Hand"
                  SnapsToDevicePixels="True" RenderOptions.EdgeMode="Aliased">
            <Canvas.RenderTransform><TranslateTransform x:Name="Bob"/></Canvas.RenderTransform>
          </Canvas>
          <!-- Tokluk barı: tilkinin hemen altında, ince, turuncu -->
          <Grid x:Name="HungerBar" Width="30" Height="4" Margin="0,4,0,0" HorizontalAlignment="Center" Background="#1A1410">
            <Border Margin="1" Background="#70000000"/>
            <Border x:Name="HungerFill" HorizontalAlignment="Left" Width="30" Margin="1">
              <Border.Background>
                <LinearGradientBrush StartPoint="0,0" EndPoint="1,0">
                  <GradientStop Color="#C96442" Offset="0"/>
                  <GradientStop Color="#F0A06F" Offset="1"/>
                </LinearGradientBrush>
              </Border.Background>
            </Border>
          </Grid>
        </StackPanel>
        <!-- Ahşap tabela: arkadaki tahta görseli koddan çizilir -->
        <Grid x:Name="Sign" VerticalAlignment="Top">
        <Grid VerticalAlignment="Center" Margin="9,2,9,2">
          <Grid.ColumnDefinitions>
            <ColumnDefinition Width="Auto"/>
            <ColumnDefinition Width="34"/>
            <ColumnDefinition Width="Auto"/>
            <ColumnDefinition Width="Auto" MinWidth="44"/>
          </Grid.ColumnDefinitions>
          <Grid.RowDefinitions>
            <RowDefinition Height="15"/><RowDefinition Height="15"/>
          </Grid.RowDefinitions>
$rowXaml
        </Grid>
        </Grid>
      </StackPanel>
      </Grid>
    </Border>
    <!-- Aç/kapa sekmesi -->
    <Border x:Name="Tab" Width="38" Height="13" HorizontalAlignment="Center"
            Background="#4E3222" BorderBrush="#1A1410" BorderThickness="2,0,2,2" Cursor="Hand"
            ToolTip="Gizle / göster">
      <Path x:Name="Chevron" Data="M0,4 L4,0 L8,4" Stroke="#F0A06F" StrokeThickness="1.6"
            StrokeStartLineCap="Round" StrokeEndLineCap="Round" StrokeLineJoin="Round"
            HorizontalAlignment="Center" VerticalAlignment="Center" RenderTransformOrigin="0.5,0.5">
        <Path.RenderTransform><RotateTransform x:Name="ChevronRot" Angle="0"/></Path.RenderTransform>
      </Path>
    </Border>
  </StackPanel>
</Window>
"@
$win    = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $xaml))
$win.FontFamily = $PixelFont   # içerideki tüm yazılar bunu miras alır
$TextMode = if ($env:TILKI_YAZI) { $env:TILKI_YAZI } else { 'Aliased' }
[Windows.Media.TextOptions]::SetTextRenderingMode($win, $TextMode)   # piksel kenarları bulanıklaşmasın
$root   = $win.FindName('Root')
$box    = $win.FindName('Box')
$tab    = $win.FindName('Tab')
$chevRot = $win.FindName('ChevronRot')
$mascot = $win.FindName('Mascot')
$bob    = $win.FindName('Bob')
for ($i = 0; $i -lt $Rows.Count; $i++) {
    $Rows[$i].Pct   = $win.FindName("Pct$i")
    $Rows[$i].Fill  = $win.FindName("Fill$i")
    $Rows[$i].Reset = $win.FindName("Reset$i")
}

$Orange = '#D97757'

# ---------- Tilkinin yaşadığı yer: piksel orman manzarası ----------
# Kutunun arkasına saate göre değişen bir manzara çizilir (gündüz / akşam / gece).
# Her "sanat pikseli" ekranda 2x2 DIP; görüntü en yakın komşu ile büyütülür, bulanıklaşmaz.
# Görüntüler arka plan fırçası olarak verilir: Image öğesi yerleşime katılıp kutuyu ekran genişliğine büyütüyordu.
$boxGrid  = $win.FindName('BoxGrid')
$signGrid = $win.FindName('Sign')
$foxStack = $win.FindName('FoxStack')

$ScenePalettes = @{
    Gunduz = @{ Sky = @('#4C9BE6', '#6DB3EE', '#9DD0F5', '#C8E8F8'); Far = '#5E9F86'; FarD = '#4C8A73'; Near = '#2F7A44'; NearD = '#22603A'
                Grass = '#5DBB4C'; GrassL = '#86D663'; GrassD = '#3E9440'; Dirt = '#7A5232'; DirtD = '#5E3D24'; Star = $null; Body = '#FFE27A'; BodyL = '#FFF6C8'; Cloud = '#FFFFFF'; CloudD = '#DCEBF5' }
    Aksam  = @{ Sky = @('#3A3478', '#7B4A8E', '#D0687A', '#F5A35C'); Far = '#6A4A78'; FarD = '#563B64'; Near = '#2F3F4A'; NearD = '#24313A'
                Grass = '#4A8A4A'; GrassL = '#6AA85A'; GrassD = '#2F6A38'; Dirt = '#6A4530'; DirtD = '#4E3222'; Star = $null; Body = '#FFB347'; BodyL = '#FFD98A'; Cloud = '#F7B8A0'; CloudD = '#D98C8C' }
    Gece   = @{ Sky = @('#0A1030', '#101A42', '#182452', '#22305F'); Far = '#1E2E52'; FarD = '#182644'; Near = '#0F2A26'; NearD = '#0A201C'
                Grass = '#1F5A3A'; GrassL = '#2C7448'; GrassD = '#164530'; Dirt = '#3A2A22'; DirtD = '#2A1E18'; Star = '#FFF7D6'; Body = '#F2EFD2'; BodyL = '#FFFFFF'; Cloud = $null; CloudD = $null }
}
# O günün gün doğumu / batımı (yerel saat, ondalık saat). NOAA'nın basit güneş formülü; internet gerekmez.
$script:sunCache = @{ Day = ''; Rise = 6.0; Set = 18.0 }
function Get-SunTimes([DateTime]$t) {
    $day = $t.ToString('yyyy-MM-dd')
    if ($script:sunCache.Day -eq $day) { return $script:sunCache }
    $lat = [double]$config.Enlem; $lon = [double]$config.Boylam
    $g = 2 * [Math]::PI / 365 * ($t.DayOfYear - 1)
    $eq = 229.18 * (0.000075 + 0.001868 * [Math]::Cos($g) - 0.032077 * [Math]::Sin($g) - 0.014615 * [Math]::Cos(2 * $g) - 0.040849 * [Math]::Sin(2 * $g))
    $decl = 0.006918 - 0.399912 * [Math]::Cos($g) + 0.070257 * [Math]::Sin($g) - 0.006758 * [Math]::Cos(2 * $g) + 0.000907 * [Math]::Sin(2 * $g) - 0.002697 * [Math]::Cos(3 * $g) + 0.00148 * [Math]::Sin(3 * $g)
    $r = [Math]::PI / 180
    $cosHa = [Math]::Cos(90.833 * $r) / ([Math]::Cos($lat * $r) * [Math]::Cos($decl)) - [Math]::Tan($lat * $r) * [Math]::Tan($decl)
    $ha = [Math]::Acos([Math]::Max(-1.0, [Math]::Min(1.0, $cosHa))) / $r
    $off = [TimeZoneInfo]::Local.GetUtcOffset($t.Date.AddHours(12)).TotalHours
    $rise = (720 - 4 * ($lon + $ha) - $eq) / 60 + $off
    $set  = (720 - 4 * ($lon - $ha) - $eq) / 60 + $off
    $script:sunCache = @{ Day = $day; Rise = $rise; Set = $set }
    $script:sunCache
}
# Gün doğumu ve batımı çevresinde ~1'er saat şafak/alacakaranlık (Aksam paleti), aradaki gündüz, gerisi gece
function Get-ScenePhase([DateTime]$t) {
    if ($env:TILKI_SAHNE) { return $env:TILKI_SAHNE }   # deneme için: Gunduz / Aksam / Gece
    $h = $t.Hour + $t.Minute / 60.0
    $s = Get-SunTimes $t
    if ($h -ge $s.Rise + 0.75 -and $h -lt $s.Set - 0.5) { 'Gunduz' }
    elseif ($h -ge $s.Rise - 0.75 -and $h -lt $s.Set + 0.75) { 'Aksam' }
    else { 'Gece' }
}
function ConvertTo-Argb([string]$hex) { [Convert]::ToInt32('FF' + $hex.TrimStart('#'), 16) }

function New-ScenePixels([int]$W, [int]$H, [string]$phase, [int]$groundY, $sign, [int]$bodyX) {
    $P = $ScenePalettes[$phase]
    $c = @{}; foreach ($k in $P.Keys) { if ($k -ne 'Sky' -and $P[$k]) { $c[$k] = ConvertTo-Argb $P[$k] } }
    $sky = @($P.Sky | ForEach-Object { ConvertTo-Argb $_ })
    $px = New-Object 'int[]' ($W * $H)
    $rnd = New-Object System.Random 7
    # Gökyüzü: 4 bant, sınırlarda dama deseni geçiş
    $band = [Math]::Max(1, [int][Math]::Ceiling($groundY / 4.0))
    for ($y = 0; $y -lt $H; $y++) {
        $b = [Math]::Min(3, [int][Math]::Floor($y / $band))
        $edge = (($y + 1) % $band -eq 0) -and $b -lt 3
        for ($x = 0; $x -lt $W; $x++) {
            $px[$y * $W + $x] = if ($edge -and (($x + $y) % 2 -eq 0)) { $sky[$b + 1] } else { $sky[$b] }
        }
    }
    $set = { param($x, $y, $col) if ($x -ge 0 -and $y -ge 0 -and $x -lt $W -and $y -lt $H) { $px[$y * $W + $x] = $col } }
    # Yıldızlar
    if ($c.Star) {
        for ($i = 0; $i -lt [int]($W / 5); $i++) {
            & $set ($rnd.Next(0, $W)) ($rnd.Next(0, [Math]::Max(1, $groundY - 8))) $c.Star
        }
    }
    # Güneş / ay (5x5 yuvarlak; gece hilal)
    $bodyY = 1
    $disc = @('.XXX.', 'XXXXX', 'XXXXX', 'XXXXX', '.XXX.')
    for ($y = 0; $y -lt 5; $y++) { for ($x = 0; $x -lt 5; $x++) {
        if ($disc[$y][$x] -eq 'X') { & $set ($bodyX + $x) ($bodyY + $y) $(if ($x -le 1 -and $y -le 1) { $c.BodyL } else { $c.Body }) }
    } }
    if ($phase -eq 'Gece') { foreach ($q in @(@(3,1),@(3,2),@(4,2),@(2,3),@(3,3))) { & $set ($bodyX + $q[0]) ($bodyY + $q[1]) $sky[0] } }
    # Bulutlar
    if ($c.Cloud) {
        $cloud = @('..XXX....', '.XXXXXX..', 'XXXXXXXXX')
        foreach ($cx in @([int]($W * 0.12), [int]($W * 0.55), [int]($W * 0.85))) {
            $cy = $rnd.Next(1, [Math]::Max(2, $groundY - 12))
            for ($y = 0; $y -lt 3; $y++) { for ($x = 0; $x -lt 9; $x++) {
                if ($cloud[$y][$x] -eq 'X') { & $set ($cx + $x) ($cy + $y) $(if ($y -eq 2) { $c.CloudD } else { $c.Cloud }) }
            } }
        }
    }
    # Çam ağacı: basamaklı üçgen
    $tree = {
        param($tx, $base, $ht, $col, $colD)
        for ($r = 0; $r -lt $ht; $r++) {
            $y = $base - $ht + $r
            $half = [int][Math]::Floor((($r % 4) + [Math]::Floor($r / 4) * 1.5) / 1.4)
            for ($x = -$half; $x -le $half; $x++) { & $set ($tx + $x) $y $(if ($x -gt 0) { $colD } else { $col }) }
        }
    }
    for ($tx = 1; $tx -lt $W; $tx += $rnd.Next(4, 7)) { & $tree $tx ($groundY + 1) ($rnd.Next(7, 11)) $c.Far $c.FarD }      # uzak ağaçlar
    for ($tx = 3; $tx -lt $W; $tx += $rnd.Next(9, 15)) { & $tree $tx ($groundY + 1) ($rnd.Next(11, 15)) $c.Near $c.NearD }   # yakın ağaçlar
    # Zemin: çimen kenarı, çimen, toprak
    for ($x = 0; $x -lt $W; $x++) {
        for ($y = $groundY; $y -lt $H; $y++) {
            $d = $y - $groundY
            $col = if ($d -eq 0) { $c.GrassL } elseif ($d -le 2) { $c.Grass } elseif ($d -eq 3) { if (($x % 3) -eq 0) { $c.GrassD } else { $c.Dirt } } else { if ((($x * 7 + $y * 3) % 11) -eq 0) { $c.DirtD } else { $c.Dirt } }
            $px[$y * $W + $x] = $col
        }
        if ($rnd.Next(0, 3) -eq 0) { & $set $x ($groundY - 1) $c.GrassL }   # çimen tutamı
    }
    # Küçük sarı çiçekler
    foreach ($fx in @([int]($W * 0.3), [int]($W * 0.97))) { & $set $fx ($groundY - 2) (ConvertTo-Argb '#FFD166'); & $set $fx ($groundY - 1) $c.GrassD }
    # Tabela direkleri
    if ($sign) {
        foreach ($postX in @(($sign.X + 4), ($sign.X + $sign.W - 6))) {
            for ($y = $sign.Y + $sign.H - 1; $y -le $groundY + 1; $y++) { & $set $postX $y (ConvertTo-Argb '#3B2412'); & $set ($postX + 1) $y (ConvertTo-Argb '#6B4220') }
        }
    }
    # Piksel çerçeve: koyu kenar, kertikli köşeler
    $edgeC = ConvertTo-Argb '#1A1410'
    for ($x = 0; $x -lt $W; $x++) { $px[$x] = $edgeC; $px[($H - 1) * $W + $x] = $edgeC }
    for ($y = 0; $y -lt $H; $y++) { $px[$y * $W] = $edgeC; $px[$y * $W + $W - 1] = $edgeC }
    foreach ($q in @(@(0, 0), @(($W - 1), 0), @(0, ($H - 1)), @(($W - 1), ($H - 1)))) { $px[$q[1] * $W + $q[0]] = 0 }
    foreach ($q in @(@(1, 1), @(($W - 2), 1), @(1, ($H - 2)), @(($W - 2), ($H - 2)))) { $px[$q[1] * $W + $q[0]] = $edgeC }
    , $px
}

# Ahşap tabela: iki tahta, damarlar, köşelerde çiviler
function New-SignPixels([int]$W, [int]$H) {
    $o = ConvertTo-Argb '#3B2412'; $base = ConvertTo-Argb '#7E4E27'; $lite = ConvertTo-Argb '#94602F'; $dark = ConvertTo-Argb '#663D1D'; $nail = ConvertTo-Argb '#D9C39A'
    $px = New-Object 'int[]' ($W * $H)
    $rnd = New-Object System.Random 3
    $mid = [int]($H / 2)
    for ($y = 0; $y -lt $H; $y++) { for ($x = 0; $x -lt $W; $x++) {
        $col = $base
        if ($y -eq 1 -or $y -eq $mid + 1) { $col = $lite }
        if ($y -eq $mid) { $col = $o }
        $px[$y * $W + $x] = $col
    } }
    for ($i = 0; $i -lt [int]($W * $H / 40); $i++) {
        $gx = $rnd.Next(2, [Math]::Max(3, $W - 6)); $gy = $rnd.Next(2, [Math]::Max(3, $H - 2)); if ($gy -eq $mid -or $gy -eq $mid + 1) { continue }
        $len = $rnd.Next(2, 6); for ($k = 0; $k -lt $len -and $gx + $k -lt $W - 1; $k++) { $px[$gy * $W + $gx + $k] = $dark }
    }
    for ($x = 0; $x -lt $W; $x++) { $px[$x] = $o; $px[($H - 1) * $W + $x] = $o }
    for ($y = 0; $y -lt $H; $y++) { $px[$y * $W] = $o; $px[$y * $W + $W - 1] = $o }
    foreach ($q in @(@(0, 0), @(($W - 1), 0), @(0, ($H - 1)), @(($W - 1), ($H - 1)))) { $px[$q[1] * $W + $q[0]] = 0 }
    foreach ($q in @(@(2, 2), @(($W - 3), 2), @(2, ($H - 3)), @(($W - 3), ($H - 3)))) { $px[$q[1] * $W + $q[0]] = $nail }
    , $px
}

# Piksel dizisinden, bulanıklaştırmadan gerilen bir arka plan fırçası
function New-PixelBrush([int]$W, [int]$H, [int[]]$pixels) {
    $bmp = [Windows.Media.Imaging.BitmapSource]::Create($W, $H, 96, 96, [Windows.Media.PixelFormats]::Bgra32, $null, $pixels, $W * 4)
    $bmp.Freeze()
    $b = New-Object Windows.Media.ImageBrush $bmp
    $b.Stretch = 'Fill'
    [Windows.Media.RenderOptions]::SetBitmapScalingMode($b, 'NearestNeighbor')
    $b
}

# Boyutlar çift DIP olsun ki her sanat pikseli tam 2x2 düşsün
function Set-EvenSize($el) {
    # %125 gibi ölçeklendirmelerde yerleşim yuvarlaması tam çift DIP vermez (ör. 301.6); küçük farkı kabul et
    $ew = [Math]::Ceiling($el.ActualWidth / 2 - 0.3) * 2; $eh = [Math]::Ceiling($el.ActualHeight / 2 - 0.3) * 2
    if ([Math]::Abs($ew - $el.ActualWidth) -gt 0.5 -or [Math]::Abs($eh - $el.ActualHeight) -gt 0.5) { $el.MinWidth = $ew; $el.MinHeight = $eh; return $false }
    $true
}

$script:sceneKey = ''
$script:signKey = ''
function Update-Scene {
    if ($boxGrid.ActualWidth -le 0 -or $signGrid.ActualWidth -le 0) { return }
    if (-not (Set-EvenSize $signGrid)) { return }   # boyut değişti; SizeChanged yeniden çağırır
    if (-not (Set-EvenSize $boxGrid)) { return }
    $W = [int]($boxGrid.ActualWidth / 2); $H = [int]($boxGrid.ActualHeight / 2)
    $sp = $signGrid.TranslatePoint((New-Object Windows.Point 0, 0), $boxGrid)
    $fp = $foxStack.TranslatePoint((New-Object Windows.Point 0, 0), $boxGrid)
    $sign = @{ X = [int][Math]::Round($sp.X / 2); Y = [int][Math]::Round($sp.Y / 2); W = [int]($signGrid.ActualWidth / 2); H = [int]($signGrid.ActualHeight / 2) }
    $groundY = [int][Math]::Round(($fp.Y + 17 * $px) / 2) - 1   # tilkinin ayakları çimene basar
    $bodyX = [int][Math]::Round(($fp.X - 23) / 2) - 2           # güneş/ay besleme sandığının üstünde (sandık: tilkinin 7+32 DIP solunda)
    $phase = Get-ScenePhase ([DateTime]::Now)
    $key = "$W,$H,$phase,$groundY,$($sign.X),$($sign.Y),$($sign.W),$($sign.H)"
    if ($key -ne $script:sceneKey) {
        $script:sceneKey = $key
        $boxGrid.Background = New-PixelBrush $W $H (New-ScenePixels $W $H $phase $groundY $sign $bodyX)
    }
    $sk = "$($sign.W),$($sign.H)"
    if ($sk -ne $script:signKey) {
        $script:signKey = $sk
        $signGrid.Background = New-PixelBrush $sign.W $sign.H (New-SignPixels $sign.W $sign.H)
    }
}
# Boyut değişince kısa bir gecikmeyle yeniden çiz; saat ilerledikçe (gündüz -> akşam -> gece) dakikada bir kontrol et
$sceneTimer = New-Object System.Windows.Threading.DispatcherTimer
$sceneTimer.Interval = [TimeSpan]::FromMilliseconds(60)
$sceneTimer.Add_Tick({ $sceneTimer.Stop(); Update-Scene })
$boxGrid.Add_SizeChanged({ $sceneTimer.Stop(); $sceneTimer.Start() })
$signGrid.Add_SizeChanged({ $sceneTimer.Stop(); $sceneTimer.Start() })
$phaseTimer = New-Object System.Windows.Threading.DispatcherTimer
$phaseTimer.Interval = [TimeSpan]::FromMinutes(1)
$phaseTimer.Add_Tick({ Update-Scene })
$phaseTimer.Start()

# ---------- Pet (kullanıcının verdiği 17x17 piksel tilki görseli: tilki.png) ----------
$px = 2
$PetColors = @{ Eye = '#1B0F0A'; Glint = '#FFFFFF'; Heart = '#FF5D7A'; Z = '#CFC8BA' }
$heartMap = @('.X.X.', 'XXXXX', '.XXX.', '..X..')
$zMap     = @('XXXX', '..X.', '.X..', 'XXXX')

function New-Pixel([double]$x, [double]$y, $color) {   # [double]: "-5" gibi argümanlar metin olarak gelmesin
    $r = New-Object System.Windows.Shapes.Rectangle
    $r.Width = $px; $r.Height = $px
    $r.Fill = [Windows.Media.BrushConverter]::new().ConvertFromString($color)
    [System.Windows.Controls.Canvas]::SetLeft($r, $x * $px)
    [System.Windows.Controls.Canvas]::SetTop($r, $y * $px)
    $r
}
function New-Sprite($rows, $color, $offX = 0, $offY = 0) {
    $c = New-Object System.Windows.Controls.Canvas
    for ($y = 0; $y -lt $rows.Count; $y++) {
        for ($x = 0; $x -lt $rows[$y].Length; $x++) {
            if ($rows[$y][$x] -eq 'X') { [void]$c.Children.Add((New-Pixel ($x + $offX) ($y + $offY) $color)) }
        }
    }
    $c
}

# Tilki görseli: her görsel pikseli 2x2 olarak, bulanıklaştırmadan (en yakın komşu) çizilir
$bmpImg = New-Object Windows.Media.Imaging.BitmapImage
$bmpImg.BeginInit()
$bmpImg.UriSource   = [Uri](Join-Path $PSScriptRoot 'tilki.png')
$bmpImg.CacheOption = 'OnLoad'
$bmpImg.EndInit()
$foxImage = New-Object System.Windows.Controls.Image
$foxImage.Source = $bmpImg
$foxImage.Width  = 17 * $px
$foxImage.Height = 17 * $px
[System.Windows.Media.RenderOptions]::SetBitmapScalingMode($foxImage, 'NearestNeighbor')
[void]$mascot.Children.Add($foxImage)

# Göz kırpma: tilkinin gözleri kapalı (^ ^) çizili; kırparken sol göz açılır, sağ göz kapalı kalır
# Sol göz görselde 7-8. sütun, 8. satırda
$winkEye = New-Object System.Windows.Controls.Canvas
[void]$winkEye.Children.Add((New-Pixel 7 7 $PetColors.Glint))
[void]$winkEye.Children.Add((New-Pixel 8 7 $PetColors.Eye))
[void]$winkEye.Children.Add((New-Pixel 7 8 $PetColors.Eye))
[void]$winkEye.Children.Add((New-Pixel 8 8 $PetColors.Eye))
$winkEye.Opacity = 0
[void]$mascot.Children.Add($winkEye)

# Eski sürümün kullandığı öğeler (bu görselde karşılıkları yok, boş kalır)
$eyeL = New-Object System.Windows.Controls.Canvas
$eyeR = New-Object System.Windows.Controls.Canvas
$spark = New-Object System.Windows.Controls.Canvas
$sleepEyes = New-Object System.Windows.Controls.Canvas
$eyeScaleL = New-Object Windows.Media.ScaleTransform
$eyeScaleR = New-Object Windows.Media.ScaleTransform
$tailTimer = New-Object System.Windows.Threading.DispatcherTimer

# Uykudayken başının üstünde uçuşan "z"
$zSprite = New-Sprite $zMap $PetColors.Z 13 -2
$zSprite.Visibility = 'Hidden'
$zSprite.RenderTransform = New-Object Windows.Media.TranslateTransform
[void]$mascot.Children.Add($zSprite)

# Tıklayınca çıkan kalp
$heart = New-Sprite $heartMap $PetColors.Heart 12 -3
$heart.Visibility = 'Hidden'
$heart.RenderTransform = New-Object Windows.Media.TranslateTransform
[void]$mascot.Children.Add($heart)

$script:sleeping = $false
$script:zStep = 0
$zTimer = New-Object System.Windows.Threading.DispatcherTimer
$zTimer.Interval = [TimeSpan]::FromMilliseconds(450)
$zTimer.Add_Tick({
    $script:zStep = ($script:zStep + 1) % 4
    $zSprite.RenderTransform.Y = (2 - $script:zStep) * $px
    $zSprite.Opacity = if ($script:zStep -eq 3) { 0 } else { 1 }
})

function Set-Sleeping([bool]$sleep) {
    if ($sleep -eq $script:sleeping) { return }
    $script:sleeping = $sleep
    $zSprite.Visibility = if ($sleep) { 'Visible' } else { 'Hidden' }
    if ($sleep) { $zTimer.Start() } else { $zTimer.Stop() }
}

# Kesikli (adım adım) animasyon: piksel görünümü bozulmasın diye ara değer üretmez
function New-StepAnim($frames, [int]$totalMs, [switch]$Forever) {
    $k = New-Object Windows.Media.Animation.DoubleAnimationUsingKeyFrames
    $k.Duration = [Windows.Duration]::new([TimeSpan]::FromMilliseconds($totalMs))
    foreach ($f in $frames) {
        [void]$k.KeyFrames.Add((New-Object Windows.Media.Animation.DiscreteDoubleKeyFrame $f[1], ([Windows.Media.Animation.KeyTime]::FromTimeSpan([TimeSpan]::FromMilliseconds($f[0])))))
    }
    if ($Forever) { $k.RepeatBehavior = [Windows.Media.Animation.RepeatBehavior]::Forever }
    $k
}

# Kalp: adım adım yukarı süzülür ve kaybolur
function Show-Heart {
    $heart.Visibility = 'Visible'
    $heart.RenderTransform.BeginAnimation([Windows.Media.TranslateTransform]::YProperty,
        (New-StepAnim @(@(0, (2 * $px)), @(150, $px), @(300, 0), @(450, -$px)) 600))
    $heart.BeginAnimation([Windows.UIElement]::OpacityProperty, (New-StepAnim @(@(0, 1), @(450, 0.5), @(600, 0)) 600))
}

# ---------- Animasyonlar ----------
function New-Anim($from, $to, $ms, [switch]$Forever, [switch]$Reverse) {
    $a = New-Object Windows.Media.Animation.DoubleAnimation
    if ($null -ne $from) { $a.From = $from }
    $a.To = $to
    $a.Duration = [Windows.Duration]::new([TimeSpan]::FromMilliseconds($ms))
    $a.AutoReverse = [bool]$Reverse
    if ($Forever) { $a.RepeatBehavior = [Windows.Media.Animation.RepeatBehavior]::Forever }
    $e = New-Object Windows.Media.Animation.SineEase
    $e.EasingMode = 'EaseInOut'
    $a.EasingFunction = $e
    $a
}

# Nefes alır gibi 1 piksel aşağı yukarı (kesikli)
$bob.BeginAnimation([Windows.Media.TranslateTransform]::YProperty, (New-StepAnim @(@(0, 0), @(700, $px)) 1400 -Forever))
$spark.BeginAnimation([Windows.UIElement]::OpacityProperty, (New-Anim 1 0.35 1100 -Forever -Reverse))

$rand = New-Object System.Random
$blinkTimer = New-Object System.Windows.Threading.DispatcherTimer
$blinkTimer.Interval = [TimeSpan]::FromSeconds(3)
$blinkTimer.Add_Tick({
    if ($script:sleeping) { return }
    foreach ($s in @($eyeScaleL, $eyeScaleR)) {
        $s.BeginAnimation([Windows.Media.ScaleTransform]::ScaleYProperty, (New-StepAnim @(@(0, 0), @(120, 1)) 140))
    }
    $blinkTimer.Interval = [TimeSpan]::FromMilliseconds($rand.Next(2200, 5500))
})
$blinkTimer.Start()

# Pete tıklayınca tek gözünü kırpar (sağ göz kapanır, biraz bekler, açılır) ve hafifçe zıplar
function Invoke-Wink {
    # Sağ göz kapanır, 450 ms kapalı kalır, açılır; aynı anda 1 piksel zıplar ve kalp çıkar
    # (uyurken göz kırpmaz, sadece kalp çıkar)
    if (-not $script:sleeping) {
        # Sol göz 450 ms açılır, sağ göz kapalı kalır: göz kırpma
        $winkEye.BeginAnimation([Windows.UIElement]::OpacityProperty, (New-StepAnim @(@(0, 1), @(450, 0)) 460))
    }
    Show-Heart
    $mascotHop.BeginAnimation([Windows.Media.TranslateTransform]::YProperty, (New-StepAnim @(@(0, -$px), @(160, 0)) 170))
}
$mascotHop = New-Object Windows.Media.TranslateTransform
$mascotGroup = New-Object Windows.Media.TransformGroup
$mascotGroup.Children.Add($bob)
$mascotGroup.Children.Add($mascotHop)
$mascot.RenderTransform = $mascotGroup
# Tek tıklama: tilkiyi sev (göz kırpar, kalp çıkar, zıplar)
# Çift tıklama: sohbet kutusunu aç/kapat (tilki düşünürken çift tıklama mesajı iptal eder)
$mascot.Add_MouseLeftButtonDown({
    param($sender, $e)
    $e.Handled = $true   # kutunun sürükleme işlemine geçmesin
    if ($e.ClickCount -ge 2) {
        if ($script:chatJob) { Stop-ChatMessage; return }
        if ($inputPopup.IsOpen) {
            $inputPopup.IsOpen = $false
            $balloon.IsOpen = $false
        } else {
            Show-ChatInput
        }
        return
    }
    Invoke-Wink
})

function New-Gradient($a, $b) {
    $g = New-Object Windows.Media.LinearGradientBrush
    $g.StartPoint = '0,0'; $g.EndPoint = '1,0'
    $g.GradientStops.Add((New-Object Windows.Media.GradientStop ([Windows.Media.ColorConverter]::ConvertFromString($a)), 0))
    $g.GradientStops.Add((New-Object Windows.Media.GradientStop ([Windows.Media.ColorConverter]::ConvertFromString($b)), 1))
    $g
}

function Update-View {
    $usage = Get-LiveUsage
    $minPct = 100
    $tip = @()
    foreach ($row in $Rows) {
        $u = $usage[$row.Key]
        if (-not $u) {
            $row.Pct.Text = '--'; $row.Reset.Text = 'veri yok'
            $row.Fill.BeginAnimation([System.Windows.FrameworkElement]::WidthProperty, (New-Anim $null 0 300))
            continue
        }
        $p = [int][Math]::Round($u.Remaining * 100)   # kalan (uyku/uyarı mantığı için)
        $used = 100 - $p                                # ekranda gösterilen: kullanılan
        if ($p -lt $minPct) { $minPct = $p }
        $row.Pct.Text   = "$used%"
        $row.Reset.Text = Format-Left $u.Reset
        # İç genişlik: bar - 2x2 DIP kenar. Genişlik 2 DIP katına yuvarlanır (piksel sınırına otursun)
        $inner = $BarWidth - 4
        $w = [Math]::Max([double]2, [Math]::Round($inner * $used / 100 / 2) * 2)
        $row.Fill.BeginAnimation([System.Windows.FrameworkElement]::WidthProperty, (New-Anim $null $w 600))
        $row.Fill.Background = if ($used -lt 50) { ConvertTo-Brush '#E07B4F' }
                               elseif ($used -lt 80) { ConvertTo-Brush '#E8B43A' }
                               else { ConvertTo-Brush '#D2483A' }
        $tip += "$($row.Label): %$used kullanıldı, sıfırlanma: $(Format-Left $u.Reset)"
    }

    # Limitlerden biri %20'nin altına inince tilki uykuya dalar
    $script:lowLimit = ($minPct -le 20)
    Update-SleepState

    if ($tip.Count -eq 0) {
        $tipText = "Henüz veri yok.`nClaude Code'da bir mesaj gönderince gelir."
    } else {
        $ageText = if ($usage.Age) { "$([int]$usage.Age.TotalMinutes) dk önce güncellendi" } else { '' }
        $tipText = ($tip -join "`n") + "`n$ageText (claude.ai + Claude Code toplamı)"
    }
    $box.ToolTip = $tipText
    # Uyarı bildirimi, sıfırlanma kutlaması, kullanım geçmişi (Ekstralar bölümünde)
    if (Get-Command Invoke-UsageHooks -ErrorAction SilentlyContinue) { Invoke-UsageHooks $usage $tipText }
}

# Uyku iki sebepten olur: limit azaldı ya da tilki uzun süre boşta kaldı
$script:lowLimit = $false
$script:idleSleep = $false
function Update-SleepState { Set-Sleeping ($script:lowLimit -or $script:idleSleep) }

# Üzerine gelince hafif büyüme
$scale = New-Object Windows.Media.ScaleTransform 1, 1
$box.RenderTransform = $scale
$box.RenderTransformOrigin = '0.5,0.5'
$box.Add_MouseEnter({
    $scale.BeginAnimation([Windows.Media.ScaleTransform]::ScaleXProperty, (New-Anim $null 1.05 150))
    $scale.BeginAnimation([Windows.Media.ScaleTransform]::ScaleYProperty, (New-Anim $null 1.05 150))
})
$box.Add_MouseLeave({
    $scale.BeginAnimation([Windows.Media.ScaleTransform]::ScaleXProperty, (New-Anim $null 1 150))
    $scale.BeginAnimation([Windows.Media.ScaleTransform]::ScaleYProperty, (New-Anim $null 1 150))
})

# ---------- Gizle / göster ----------
# Gizliyken pencere yukarı kayar; ekranın üst kenarında yalnızca sekme görünür kalır.
function Get-HiddenTop { -($root.Margin.Top + $box.ActualHeight) }

function Move-WindowTop($to, $ms) {
    $a = New-Anim $null $to $ms
    $w = $win   # closure içinde script değişkenleri görünmediği için yerel kopya
    # Animasyon bitince konumu serbest bırak ki sürükleme çalışsın
    $a.Add_Completed({ $w.BeginAnimation([Windows.Window]::TopProperty, $null); $w.Top = $to }.GetNewClosure())
    $win.BeginAnimation([Windows.Window]::TopProperty, $a)
}

function Set-Hidden([bool]$hidden, [int]$ms = 350) {
    $config.Gizli = $hidden; Save-Config
    if ($hidden) {
        # Gizlenirken açık sohbet pencereleri de kapansın
        if ($inputPopup) { $inputPopup.IsOpen = $false }
        if ($balloon) { $balloon.IsOpen = $false }
        Move-WindowTop (Get-HiddenTop) $ms
        $box.BeginAnimation([Windows.UIElement]::OpacityProperty, (New-Anim $null 0 $ms))
        $chevRot.BeginAnimation([Windows.Media.RotateTransform]::AngleProperty, (New-Anim $null 180 $ms))
    } else {
        Move-WindowTop ([double]$config.Top) $ms
        $box.BeginAnimation([Windows.UIElement]::OpacityProperty, (New-Anim $null 1 $ms))
        $chevRot.BeginAnimation([Windows.Media.RotateTransform]::AngleProperty, (New-Anim $null 0 $ms))
    }
}

$tab.Add_MouseLeftButtonUp({ Set-Hidden (-not $config.Gizli) })
$tab.Add_MouseEnter({ $tab.Background = [Windows.Media.BrushConverter]::new().ConvertFromString('#6A4530') })
$tab.Add_MouseLeave({ $tab.Background = [Windows.Media.BrushConverter]::new().ConvertFromString('#4E3222') })

# Kutudan sürükleyerek taşıma (gizliyken taşınmaz), konumu hatırlama
$box.Add_MouseLeftButtonDown({
    if ($config.Gizli) { return }
    $win.DragMove()
    $config.Left = $win.Left; $config.Top = [Math]::Max([double]0, $win.Top); Save-Config
})

# ---------- Sağ tık menüsü ----------
$menu = New-Object System.Windows.Controls.ContextMenu
function Add-MenuItem($text, $action) {
    $mi = New-Object System.Windows.Controls.MenuItem
    $mi.Header = $text; $mi.Add_Click($action); [void]$menu.Items.Add($mi)
}
Add-MenuItem 'Şimdi yenile' { Update-View }
Add-MenuItem 'Gizle' { Set-Hidden $true }
[void]$menu.Items.Add((New-Object System.Windows.Controls.Separator))
Add-MenuItem 'Kapat' {
    $fade = New-Anim $null 0 250
    $fade.Add_Completed({ $win.Close() })
    $win.BeginAnimation([Windows.UIElement]::OpacityProperty, $fade)
}
$box.ContextMenu = $menu

# ---------- Sohbet: tilkiye tıkla, yaz, Claude Code (claude -p) cevaplasın ----------
$ClaudeExe = (Get-Command claude -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1).Source
if (-not $ClaudeExe) { $ClaudeExe = Join-Path $env:USERPROFILE '.local\bin\claude.exe' }
# Varsayılan: sadece okuma araçları otomatik izinli. Düzenleme araçları mevcut ama izinsiz:
# Claude dosya değiştirmek isterse reddedilir ve permission_denials'a yazılır, tilki onay sorar.
# Komut araçları (Bash, PowerShell) her durumda kapalı.
$ChatToolArgs     = '--permission-mode default --allowedTools "Read,Grep,Glob" --disallowedTools "Bash,PowerShell"'
$ChatEditToolArgs = '--permission-mode default --allowedTools "Read,Grep,Glob,Edit,Write,NotebookEdit" --disallowedTools "Bash,PowerShell"'
$EditToolNames    = @('Edit', 'Write', 'NotebookEdit', 'MultiEdit')
$ChatTimeoutMs = 300000
$PreviewChars  = 280
$script:chatSession = $null   # ilk cevaptan gelen session_id; sonraki mesajlar --resume ile bu konuşmaya devam eder
$script:chatJob = $null

$brushConv = [Windows.Media.BrushConverter]::new()
function ConvertTo-Brush($hex) { $brushConv.ConvertFromString($hex) }

# --- Piksel tarzı düğme ve yazı kutusu şablonları ---
# Kare köşe, 2 DIP koyu kenar, üstte ince ışık, altta ince gölge. Üstüne gelince açılır, basınca kararır.
$PixelButtonTemplate = [Windows.Markup.XamlReader]::Parse(@'
<ControlTemplate TargetType="Button" xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
                 xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml">
  <Grid SnapsToDevicePixels="True">
    <Border Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}"
            BorderThickness="{TemplateBinding BorderThickness}" Padding="{TemplateBinding Padding}">
      <ContentPresenter HorizontalAlignment="{TemplateBinding HorizontalContentAlignment}"
                        VerticalAlignment="{TemplateBinding VerticalContentAlignment}"/>
    </Border>
    <Rectangle Height="2" VerticalAlignment="Top" Margin="{TemplateBinding BorderThickness}" Fill="#22FFFFFF" IsHitTestVisible="False"/>
    <Rectangle Height="2" VerticalAlignment="Bottom" Margin="{TemplateBinding BorderThickness}" Fill="#38000000" IsHitTestVisible="False"/>
    <Rectangle x:Name="Hi" Margin="{TemplateBinding BorderThickness}" Fill="#24FFFFFF" Visibility="Collapsed" IsHitTestVisible="False"/>
    <Rectangle x:Name="Dn" Margin="{TemplateBinding BorderThickness}" Fill="#30000000" Visibility="Collapsed" IsHitTestVisible="False"/>
  </Grid>
  <ControlTemplate.Triggers>
    <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Hi" Property="Visibility" Value="Visible"/></Trigger>
    <Trigger Property="IsPressed" Value="True"><Setter TargetName="Dn" Property="Visibility" Value="Visible"/></Trigger>
    <Trigger Property="IsEnabled" Value="False"><Setter Property="Opacity" Value="0.5"/></Trigger>
  </ControlTemplate.Triggers>
</ControlTemplate>
'@)
# Arka planı olmayan küçük düğmeler (×) için: ışık/gölge çizgisi yok, sadece üstüne gelince hafif koyulaşır
$PixelFlatButtonTemplate = [Windows.Markup.XamlReader]::Parse(@'
<ControlTemplate TargetType="Button" xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
                 xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml">
  <Border x:Name="B" Background="Transparent" Padding="{TemplateBinding Padding}">
    <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
  </Border>
  <ControlTemplate.Triggers>
    <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="B" Property="Background" Value="#22000000"/></Trigger>
  </ControlTemplate.Triggers>
</ControlTemplate>
'@)
# Varsayılan yazı kutusu odaklanınca mavi kenar çiziyordu; bu şablon kenarı sabit tutar
$PixelTextBoxTemplate = [Windows.Markup.XamlReader]::Parse(@'
<ControlTemplate TargetType="TextBox" xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
                 xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml">
  <Border Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}"
          BorderThickness="{TemplateBinding BorderThickness}" SnapsToDevicePixels="True">
    <ScrollViewer x:Name="PART_ContentHost" Padding="{TemplateBinding Padding}"
                  VerticalAlignment="{TemplateBinding VerticalContentAlignment}" Focusable="False"
                  HorizontalScrollBarVisibility="Hidden" VerticalScrollBarVisibility="Hidden"/>
  </Border>
</ControlTemplate>
'@)
# Tema renkleri (ahşap / parşömen)
$Theme = @{
    Edge = '#1A1410'; WoodDark = '#4E3222'; Cream = '#F1D9AE'; Ink = '#3B2412'; Accent = '#F0A06F'
    Send = '#D97757'; SendEdge = '#5A2410'; Field = '#2A1A0C'; FieldText = '#FFF4DC'
    Paper = '#F3E3C3'; PaperDark = '#E3CDA0'; Title = '#A0461E'
}
function Set-PixelButton($b, [string]$bg, [string]$fg, [string]$edge = $Theme.Edge) {
    $b.Template = $PixelButtonTemplate
    $b.Background = ConvertTo-Brush $bg; $b.Foreground = ConvertTo-Brush $fg
    $b.BorderBrush = ConvertTo-Brush $edge; $b.BorderThickness = 2
    $b.Cursor = 'Hand'
}
# Sert, bulanık olmayan piksel gölge
function New-PixelShadow { New-Object Windows.Media.Effects.DropShadowEffect -Property @{ BlurRadius = 0; ShadowDepth = 3; Direction = 300; Opacity = 0.35 } }

# --- Yazı kutusu (tilkinin altında açılır) ---
$inputPopup = New-Object System.Windows.Controls.Primitives.Popup
$inputPopup.AllowsTransparency = $true
$inputPopup.PlacementTarget = $box
$inputPopup.Placement = 'Bottom'
$inputPopup.VerticalOffset = 4
# Kendiliğinden kapanmasın: kapanmayı tilki tıklaması, Esc, gönderme ve pencere değişimi yönetir
$inputPopup.StaysOpen = $true
# Ahşap tahta: tabelayla aynı çizim (iki tahta, damarlar, çiviler), boyut değişince yeniden çizilir
$inputBorder = New-Object System.Windows.Controls.Border
$inputBorder.Background = ConvertTo-Brush '#7E4E27'
$inputBorder.Padding = '8,8,8,8'
$inputBorder.Effect = New-PixelShadow
$inputBorder.Add_SizeChanged({
    $w = [int][Math]::Round($inputBorder.ActualWidth / 2); $h = [int][Math]::Round($inputBorder.ActualHeight / 2)
    if ($w -ge 8 -and $h -ge 6) { $inputBorder.Background = New-PixelBrush $w $h (New-SignPixels $w $h) }
})
$inputRow = New-Object System.Windows.Controls.DockPanel
$sendBtn = New-Object System.Windows.Controls.Button
$sendBtn.Content = 'Gönder'
$sendBtn.Padding = '10,4,10,4'
$sendBtn.FontSize = $PixelFontSize
$sendBtn.Margin = '6,0,0,0'
Set-PixelButton $sendBtn $Theme.Send '#FFF8E8' $Theme.SendEdge
[System.Windows.Controls.DockPanel]::SetDock($sendBtn, 'Right')
$chatInput = New-Object System.Windows.Controls.TextBox
$chatInput.Template = $PixelTextBoxTemplate
$chatInput.Width = 250
$chatInput.FontSize = $PixelFontSize
$chatInput.Padding = '4,4,4,4'
$chatInput.VerticalContentAlignment = 'Center'
$chatInput.Background = ConvertTo-Brush $Theme.Field
$chatInput.Foreground = ConvertTo-Brush $Theme.FieldText
$chatInput.CaretBrush = ConvertTo-Brush $Theme.FieldText
$chatInput.SelectionBrush = ConvertTo-Brush $Theme.Accent
$chatInput.BorderBrush = ConvertTo-Brush $Theme.Edge
$chatInput.BorderThickness = 2
$chatInput.ToolTip = 'Enter: gönder · Esc: kapat · Ctrl+V: resim/dosya yapıştır'
# Ek düğmesi: resim/dosya seç
$attachBtn = New-Object System.Windows.Controls.Button
$attachBtn.Content = '+'
$attachBtn.FontSize = 18   # Monocraft ızgarasına oturan boyut (1 yazı pikseli = 2 DIP)
$attachBtn.Padding = '7,0,7,0'
$attachBtn.Margin = '0,0,6,0'
$attachBtn.VerticalContentAlignment = 'Center'
Set-PixelButton $attachBtn $Theme.WoodDark $Theme.Accent
$attachBtn.ToolTip = 'Resim veya dosya ekle (tilkinin üstüne sürükleyip bırakabilir ya da Ctrl+V ile yapıştırabilirsin)'
[System.Windows.Controls.DockPanel]::SetDock($attachBtn, 'Left')
[void]$inputRow.Children.Add($sendBtn)
[void]$inputRow.Children.Add($attachBtn)
[void]$inputRow.Children.Add($chatInput)

# --- Ekler: sürükle-bırak, Ctrl+V ya da + düğmesi ile eklenen resim/dosyalar; mesajla birlikte gönderilir ---
$AttachDir = Join-Path $PSScriptRoot 'ekler'   # yapıştırılan ekran görüntüleri buraya kaydedilir
$ImageExts = @('.png', '.jpg', '.jpeg', '.gif', '.webp', '.bmp')
$MaxAttachments = 5
$script:attachments = New-Object System.Collections.ArrayList
# 7 günden eski yapıştırılmış resimleri temizle
if (Test-Path $AttachDir) {
    Get-ChildItem $AttachDir -File | Where-Object { $_.LastWriteTime -lt (Get-Date).AddDays(-7) } | Remove-Item -Force -ErrorAction SilentlyContinue
}
$attachPanel = New-Object System.Windows.Controls.WrapPanel
$attachPanel.Margin = '0,0,0,6'
$attachPanel.MaxWidth = 340
$attachPanel.Visibility = 'Collapsed'

function Test-IsImage([string]$path) { $ImageExts -contains ([IO.Path]::GetExtension($path).ToLowerInvariant()) }

function Update-AttachChips {
    $attachPanel.Children.Clear()
    $attachPanel.Visibility = if ($script:attachments.Count -gt 0) { 'Visible' } else { 'Collapsed' }
    foreach ($a in $script:attachments) {
        $chip = New-Object System.Windows.Controls.Border
        $chip.Background = ConvertTo-Brush $Theme.WoodDark
        $chip.BorderBrush = ConvertTo-Brush $Theme.Edge
        $chip.BorderThickness = 2
        $chip.Padding = '4,2,2,2'
        $chip.Margin = '0,0,5,4'
        $chip.ToolTip = $a
        $sp = New-Object System.Windows.Controls.StackPanel
        $sp.Orientation = 'Horizontal'
        if (Test-IsImage $a) {
            try {
                $bmp = New-Object System.Windows.Media.Imaging.BitmapImage
                $bmp.BeginInit()
                $bmp.UriSource = New-Object Uri $a
                $bmp.DecodePixelHeight = 40
                $bmp.CacheOption = 'OnLoad'   # dosyayı kilitlemesin
                $bmp.EndInit()
                $img = New-Object System.Windows.Controls.Image
                $img.Source = $bmp; $img.Height = 20; $img.Margin = '0,0,4,0'
                [void]$sp.Children.Add($img)
            } catch {}
        }
        $name = Split-Path $a -Leaf
        if ($name.Length -gt 22) { $name = $name.Substring(0, 19) + '…' }
        $t = New-Object System.Windows.Controls.TextBlock
        $t.Text = $name; $t.FontSize = $PixelFontSize; $t.VerticalAlignment = 'Center'
        $t.Foreground = ConvertTo-Brush $Theme.Cream
        $x = New-Object System.Windows.Controls.Button
        $x.Content = '×'; $x.Tag = $a; $x.FontSize = $PixelFontSize; $x.Padding = '4,0,4,0'; $x.Margin = '4,0,0,0'
        $x.Template = $PixelFlatButtonTemplate
        $x.Foreground = ConvertTo-Brush $Theme.Accent; $x.Cursor = 'Hand'; $x.ToolTip = 'Eki kaldır'
        $x.Add_Click({ param($s, $e) $script:attachments.Remove([string]$s.Tag); Update-AttachChips })
        [void]$sp.Children.Add($t)
        [void]$sp.Children.Add($x)
        $chip.Child = $sp
        [void]$attachPanel.Children.Add($chip)
    }
    Update-BalloonOffset
}

function Add-Attachment([string]$path) {
    if (-not $path -or -not (Test-Path $path)) { return }
    $full = [IO.Path]::GetFullPath($path)
    if ($script:attachments -contains $full) { return }
    if ($script:attachments.Count -ge $MaxAttachments) { Show-Balloon "En fazla $MaxAttachments ek gönderebilirsin."; return }
    [void]$script:attachments.Add($full)
    Update-AttachChips
}

# Panodaki resmi (ekran görüntüsü vb.) PNG olarak kaydedip ekler
function Add-ClipboardImage {
    $img = [System.Windows.Forms.Clipboard]::GetImage()
    if (-not $img) { return $false }
    if (-not (Test-Path $AttachDir)) { [void](New-Item -ItemType Directory -Path $AttachDir) }
    $file = Join-Path $AttachDir ('yapistirilan_' + (Get-Date -Format 'yyyyMMdd_HHmmss_fff') + '.png')
    try { $img.Save($file, [System.Drawing.Imaging.ImageFormat]::Png) } finally { $img.Dispose() }
    Add-Attachment $file
    $true
}

function Select-AttachmentFiles {
    $dlg = New-Object Microsoft.Win32.OpenFileDialog
    $dlg.Title = 'Tilkiye gönderilecek resim veya dosyayı seç'
    $dlg.Multiselect = $true
    $dlg.Filter = 'Resimler|*.png;*.jpg;*.jpeg;*.gif;*.webp;*.bmp|Tüm dosyalar|*.*'
    if ($dlg.ShowDialog()) { foreach ($f in $dlg.FileNames) { Add-Attachment $f } }
    Show-ChatInput
}
$attachBtn.Add_Click({ Select-AttachmentFiles })

# Balon, yazı kutusu açıkken onun altına kaysın (ekler eklenince kutu uzar)
function Get-BalloonOffset {
    if (-not $inputPopup.IsOpen) { return 2 }
    $inputWrap.UpdateLayout()
    $h = $inputWrap.ActualHeight   # sohbet kutusu + altındaki gizle sekmesi
    if ($h -le 0) { return 76 }
    $h + 8
}
function Update-BalloonOffset {
    if (-not $balloon -or -not $balloon.IsOpen) { return }
    $off = Get-BalloonOffset
    if ($balloon.VerticalOffset -ne $off) { $balloon.VerticalOffset = $off; $balloon.IsOpen = $false; $balloon.IsOpen = $true }
}

# Hızlı komutlar: tek tıkla hazır soru gönderir
$QuickCommands = @(
    # Özetle: ek varsa (PDF, dosya, klasör, resim) onları, yoksa çalışma klasörünü özetler
    @{ Text = 'Özetle';            Prompt = 'Bu klasörün içeriğine bak ve neyin ne işe yaradığını kısaca özetle.'
       AttachPrompt = 'Eklediğim her şeyi özetle. PDF ya da belgeyse içeriğini oku ve ana fikirleri, önemli noktaları kısaca özetle (uzun PDF''lerde sayfa sayfa oku). Klasörse içindekilere bak ve neyin ne işe yaradığını kısaca özetle. Resimse ne gösterdiğini anlat.' },
    @{ Text = 'Son değişiklikler'; Prompt = 'Bu klasörde en son değiştirilen dosyalara bak ve içlerinde ne olduğunu, son yapılan işi kısaca açıkla.' },
    @{ Text = 'Hata var mı?';      Prompt = 'Bu klasördeki kodu incele. Bariz hata, eksik ya da riskli bir şey varsa kısaca listele; yoksa sorun görmediğini söyle.' }
)
$quickRow = New-Object System.Windows.Controls.WrapPanel
$quickRow.Margin = '0,8,0,0'
foreach ($qc in $QuickCommands) {
    $qb = New-Object System.Windows.Controls.Button
    $qb.Content = $qc.Text; $qb.Tag = $qc
    $qb.Padding = '8,4,8,4'; $qb.Margin = '0,0,6,0'; $qb.FontSize = $PixelFontSize
    Set-PixelButton $qb $Theme.WoodDark $Theme.Cream
    if ($qc.AttachPrompt) { $qb.ToolTip = 'Ek (PDF, dosya, klasör) varsa onları, yoksa çalışma klasörünü özetler' }
    $qb.Add_Click({
        param($s, $e)
        $cmd = $s.Tag
        $hasFiles = @($script:attachments | Where-Object { Test-Path $_ }).Count -gt 0
        if ($cmd.AttachPrompt -and $hasFiles) { Submit-ChatInput -PresetText $cmd.AttachPrompt -PresetLabel $cmd.Text }
        else { Send-ChatMessage ([string]$cmd.Prompt) -Display ([string]$cmd.Text) }
    })
    [void]$quickRow.Children.Add($qb)
}
$historyBtn = New-Object System.Windows.Controls.Button
$historyBtn.Content = 'Geçmiş'
$historyBtn.Padding = '8,4,8,4'; $historyBtn.FontSize = $PixelFontSize
Set-PixelButton $historyBtn $Theme.WoodDark $Theme.Accent
$historyBtn.Add_Click({ $inputPopup.IsOpen = $false; Show-ChatHistoryWindow })
[void]$quickRow.Children.Add($historyBtn)

$inputStack = New-Object System.Windows.Controls.StackPanel
[void]$inputStack.Children.Add($attachPanel)
[void]$inputStack.Children.Add($inputRow)
[void]$inputStack.Children.Add($quickRow)
$inputBorder.Child = $inputStack

# Gizle sekmesi (^): sohbet kutusu açıkken kutunun altında kalıp basılamıyordu.
# Kutu açıkken asıl sekme gizlenir, aynısı sohbet kutusunun alt ortasında görünür.
$popupTab = New-Object System.Windows.Controls.Border
$popupTab.Width = 38; $popupTab.Height = 13
$popupTab.HorizontalAlignment = 'Center'
$popupTab.Background = ConvertTo-Brush '#4E3222'
$popupTab.BorderBrush = ConvertTo-Brush '#1A1410'
$popupTab.BorderThickness = '2,0,2,2'
$popupTab.Cursor = 'Hand'
$popupTab.ToolTip = 'Gizle'
$popupChevron = New-Object System.Windows.Shapes.Path
$popupChevron.Data = [Windows.Media.Geometry]::Parse('M0,4 L4,0 L8,4')
$popupChevron.Stroke = ConvertTo-Brush '#F0A06F'
$popupChevron.StrokeThickness = 1.6
$popupChevron.StrokeStartLineCap = 'Round'; $popupChevron.StrokeEndLineCap = 'Round'; $popupChevron.StrokeLineJoin = 'Round'
$popupChevron.HorizontalAlignment = 'Center'; $popupChevron.VerticalAlignment = 'Center'
$popupTab.Child = $popupChevron
$popupTab.Add_MouseEnter({ $popupTab.Background = ConvertTo-Brush '#6A4530' })
$popupTab.Add_MouseLeave({ $popupTab.Background = ConvertTo-Brush '#4E3222' })
$popupTab.Add_MouseLeftButtonUp({ param($s, $e) $e.Handled = $true; Set-Hidden $true })

$inputWrap = New-Object System.Windows.Controls.StackPanel
$inputWrap.Margin = '0,0,4,4'   # piksel gölge açılır pencerenin dışına taşıp kesilmesin
[void]$inputWrap.Children.Add($inputBorder)
[void]$inputWrap.Children.Add($popupTab)
$inputPopup.Child = $inputWrap
$inputPopup.Add_Opened({ $tab.Visibility = 'Hidden' })
$inputPopup.Add_Closed({ $tab.Visibility = 'Visible' })

# --- Konuşma balonu ---
$balloon = New-Object System.Windows.Controls.Primitives.Popup
$balloon.AllowsTransparency = $true
$balloon.PlacementTarget = $box
$balloon.Placement = 'Bottom'
$balloon.VerticalOffset = 2
$balloon.StaysOpen = $true
$balloonRoot = New-Object System.Windows.Controls.StackPanel
$balloonRoot.Margin = '0,0,4,4'   # piksel gölge kesilmesin
# Parşömen balon: basamaklı piksel kuyruk (K: kenar, P: kağıt). Son satır balonun üst kenarının üstüne biner.
$balloonTail = New-Object System.Windows.Controls.Canvas
$tailMap = @('...KK...', '..KPPK..', '.KPPPPK.', 'KPPPPPPK')
for ($y = 0; $y -lt $tailMap.Count; $y++) {
    for ($x = 0; $x -lt 8; $x++) {
        $ch = [string]$tailMap[$y][$x]
        if ($ch -ne '.') { [void]$balloonTail.Children.Add((New-Pixel $x $y $(if ($ch -eq 'K') { $Theme.Ink } else { $Theme.Paper }))) }
    }
}
$balloonTail.Width = 8 * $px; $balloonTail.Height = 4 * $px
$balloonTail.Margin = "14,0,0,-$px"
$balloonTail.HorizontalAlignment = 'Left'
[System.Windows.Controls.Panel]::SetZIndex($balloonTail, 1)
$balloonBody = New-Object System.Windows.Controls.Border
$balloonBody.Background = ConvertTo-Brush $Theme.Paper
$balloonBody.BorderBrush = ConvertTo-Brush $Theme.Ink
$balloonBody.BorderThickness = 2
$balloonBody.Padding = '10,6,10,8'
$balloonBody.MaxWidth = 360
$balloonBody.Effect = New-PixelShadow
$balloonStack = New-Object System.Windows.Controls.StackPanel
$balloonHeader = New-Object System.Windows.Controls.DockPanel
$closeBtn = New-Object System.Windows.Controls.Button
$closeBtn.Content = '×'
$closeBtn.FontSize = $PixelFontSize
$closeBtn.Padding = '4,0,4,0'
$closeBtn.Template = $PixelFlatButtonTemplate
$closeBtn.Foreground = ConvertTo-Brush '#7A4C26'
$closeBtn.Cursor = 'Hand'
[System.Windows.Controls.DockPanel]::SetDock($closeBtn, 'Right')
$balloonTitle = New-Object System.Windows.Controls.TextBlock
$balloonTitle.Text = 'Tilki'
$balloonTitle.FontSize = $PixelFontSize
$balloonTitle.Foreground = ConvertTo-Brush $Theme.Title
$balloonTitle.VerticalAlignment = 'Center'
[void]$balloonHeader.Children.Add($closeBtn)
[void]$balloonHeader.Children.Add($balloonTitle)
# Seçilip kopyalanabilsin diye salt okunur TextBox
$balloonText = New-Object System.Windows.Controls.TextBox
$balloonText.IsReadOnly = $true
$balloonText.TextWrapping = 'Wrap'
$balloonText.BorderThickness = 0
$balloonText.Background = [Windows.Media.Brushes]::Transparent
$balloonText.Foreground = ConvertTo-Brush $Theme.Ink
$balloonText.SelectionBrush = ConvertTo-Brush $Theme.Accent
$balloonText.FontSize = $PixelFontSize
$balloonText.Padding = '0'
$balloonScroll = New-Object System.Windows.Controls.ScrollViewer
$balloonScroll.VerticalScrollBarVisibility = 'Auto'
$balloonScroll.Content = $balloonText
$moreBtn = New-Object System.Windows.Controls.Button
$moreBtn.Content = 'devamı...'
$moreBtn.HorizontalAlignment = 'Left'
$moreBtn.Margin = '0,6,0,0'
$moreBtn.Padding = '8,3,8,3'
$moreBtn.FontSize = $PixelFontSize
Set-PixelButton $moreBtn $Theme.PaperDark $Theme.Title $Theme.Ink
[void]$balloonStack.Children.Add($balloonHeader)
[void]$balloonStack.Children.Add($balloonScroll)
[void]$balloonStack.Children.Add($moreBtn)

# Onay düğmeleri (tilki dosya değiştirmek istediğinde görünür)
function New-SmallButton($text, $bg, $fg) {
    $b = New-Object System.Windows.Controls.Button
    $b.Content = $text; $b.Padding = '10,4,10,4'; $b.Margin = '0,0,6,0'; $b.FontSize = $PixelFontSize
    Set-PixelButton $b $bg $fg $Theme.Ink
    $b
}
$approvePanel = New-Object System.Windows.Controls.StackPanel
$approvePanel.Orientation = 'Horizontal'
$approvePanel.Margin = '0,6,0,0'
$approvePanel.Visibility = 'Collapsed'
$approveBtn = New-SmallButton 'Onayla' '#4F9D69' '#FFFFFF'
$rejectBtn  = New-SmallButton 'Reddet' $Theme.PaperDark $Theme.Ink
[void]$approvePanel.Children.Add($approveBtn)
[void]$approvePanel.Children.Add($rejectBtn)
[void]$balloonStack.Children.Add($approvePanel)
$approveBtn.Add_Click({
    $approvePanel.Visibility = 'Collapsed'
    # Aynı oturumda, bu sefer düzenleme izniyle (komut araçları yine kapalı)
    Send-ChatMessage 'Onaylıyorum. Az önce yapmak istediğin dosya değişikliklerini şimdi yap ve ne yaptığını kısaca söyle.' -AllowEdits -Display '(Değişiklikler onaylandı)'
})
$rejectBtn.Add_Click({
    $approvePanel.Visibility = 'Collapsed'
    Add-ChatHistory '(Değişiklikler reddedildi)' 'Dosyalara dokunulmadı.'
    Show-Balloon 'Tamam, dosyalara dokunmadım.'
})
$balloonBody.Child = $balloonStack
[void]$balloonRoot.Children.Add($balloonTail)
[void]$balloonRoot.Children.Add($balloonBody)
$balloon.Child = $balloonRoot

$script:fullAnswer = ''
function Show-Balloon([string]$text, [string]$title = 'Tilki') {
    $script:fullAnswer = $text.Trim()
    $balloonTitle.Text = $title
    $approvePanel.Visibility = 'Collapsed'
    $balloonScroll.MaxHeight = [double]::PositiveInfinity
    if ($script:fullAnswer.Length -gt $PreviewChars) {
        # Kelime ortasında kesmemek için son boşluğa kadar kısalt
        $cut = $script:fullAnswer.Substring(0, $PreviewChars)
        $sp = $cut.LastIndexOf(' ')
        if ($sp -gt $PreviewChars * 0.6) { $cut = $cut.Substring(0, $sp) }
        $balloonText.Text = $cut.TrimEnd() + ' …'
        $moreBtn.Visibility = 'Visible'
    } else {
        $balloonText.Text = $script:fullAnswer
        $moreBtn.Visibility = 'Collapsed'
    }
    $balloon.VerticalOffset = Get-BalloonOffset
    $balloon.IsOpen = $false; $balloon.IsOpen = $true   # yeniden konumlansın
}
$moreBtn.Add_Click({
    $balloonText.Text = $script:fullAnswer
    $balloonScroll.MaxHeight = 320
    $moreBtn.Visibility = 'Collapsed'
})
$closeBtn.Add_Click({ $balloon.IsOpen = $false })

# --- Düşünme animasyonu: başın üstünde piksel düşünce bulutu, noktalar sırayla yanar; tilki hafifçe sallanır ---
$thinkCloud = New-Sprite @('.XXXXXXX.', 'XXXXXXXXX', '.XXXXXXX.', '.........', 'X........') '#FAF9F5' 11 -6
$thinkDots = @()
foreach ($dx in 2, 4, 6) {
    $dot = New-Pixel (11 + $dx) -5 '#C9C3B8'
    [void]$thinkCloud.Children.Add($dot)
    $thinkDots += $dot
}
$thinkCloud.Visibility = 'Hidden'
[void]$mascot.Children.Add($thinkCloud)
$dotOn  = ConvertTo-Brush '#C96442'
$dotOff = ConvertTo-Brush '#C9C3B8'
$script:thinkStep = 0
$thinkTimer = New-Object System.Windows.Threading.DispatcherTimer
$thinkTimer.Interval = [TimeSpan]::FromMilliseconds(300)
$thinkTimer.Add_Tick({
    $script:thinkStep = ($script:thinkStep + 1) % 4
    for ($i = 0; $i -lt 3; $i++) { $thinkDots[$i].Fill = if ($i -lt $script:thinkStep) { $dotOn } else { $dotOff } }
})
function Set-Thinking([bool]$on) {
    if ($on) {
        $thinkCloud.Visibility = 'Visible'; $zSprite.Opacity = 0
        $thinkTimer.Start()
        # Sağa sola 1 piksellik kesikli sallanma
        $mascotHop.BeginAnimation([Windows.Media.TranslateTransform]::XProperty,
            (New-StepAnim @(@(0, 0), @(400, $px), @(800, 0), @(1200, -$px)) 1600 -Forever))
    } else {
        $thinkCloud.Visibility = 'Hidden'; $zSprite.Opacity = 1
        $thinkTimer.Stop()
        $mascotHop.BeginAnimation([Windows.Media.TranslateTransform]::XProperty, $null)
        $mascotHop.X = 0
    }
}

# --- Arka plan işçisi: ayrı runspace (ayrı thread) içinde claude -p çalıştırır ---
$chatWorker = {
    param($exe, $arguments, $workDir, $message, $timeoutMs, $shared)
    try {
        $psi = New-Object System.Diagnostics.ProcessStartInfo $exe
        $psi.Arguments = $arguments
        $psi.WorkingDirectory = $workDir
        $psi.UseShellExecute = $false
        $psi.CreateNoWindow = $true
        $psi.RedirectStandardInput = $true
        $psi.RedirectStandardOutput = $true
        $psi.RedirectStandardError = $true
        $psi.StandardOutputEncoding = [Text.Encoding]::UTF8
        $psi.StandardErrorEncoding = [Text.Encoding]::UTF8
        $p = [System.Diagnostics.Process]::Start($psi)
        # Arayüz thread'i iptal edebilsin diye süreç paylaşılır; iptal başlatmadan önce geldiyse hemen durdur
        $shared.Pid = $p.Id
        if ($shared.Cancel) { try { & taskkill.exe /T /F /PID $p.Id 2>&1 | Out-Null } catch {} }
        # Mesaj stdin üzerinden UTF-8 gönderilir: Türkçe karakter ve tırnaklar bozulmaz
        $bytes = (New-Object Text.UTF8Encoding $false).GetBytes($message)
        $p.StandardInput.BaseStream.Write($bytes, 0, $bytes.Length)
        $p.StandardInput.Close()
        $outTask = $p.StandardOutput.ReadToEndAsync()
        $errTask = $p.StandardError.ReadToEndAsync()
        if (-not $p.WaitForExit($timeoutMs)) {
            try { $p.Kill() } catch {}
            return @{ TimedOut = $true; Out = ''; Err = ''; Code = -1 }
        }
        $p.WaitForExit()
        @{ TimedOut = $false; Out = $outTask.Result; Err = $errTask.Result; Code = $p.ExitCode }
    } catch {
        @{ TimedOut = $false; Out = ''; Err = $_.Exception.Message; Code = -1 }
    }
}

function Send-ChatMessage([string]$message, [switch]$AllowEdits, [string[]]$AddDirs, [string]$Display) {
    $message = $message.Trim()
    if (-not $message -or $script:chatJob) { return }
    $inputPopup.IsOpen = $false
    $balloon.IsOpen = $false
    $workDir = [string]$config.CalismaKlasoru
    if (-not (Test-Path $workDir)) { Show-Balloon "Çalışma klasörü bulunamadı:`n$workDir`nSağ tık > Çalışma klasörü... ile seçin." 'Hata'; return }
    $toolArgs = if ($AllowEdits) { $ChatEditToolArgs } else { $ChatToolArgs }
    $arguments = "-p --output-format json $toolArgs"
    foreach ($dir in $AddDirs) { if ($dir) { $arguments += " --add-dir `"$dir`"" } }
    if ($script:chatSession) { $arguments += " --resume $($script:chatSession)" }

    $shared = [hashtable]::Synchronized(@{ Pid = 0; Cancel = $false })
    $ps = [PowerShell]::Create()   # kendi runspace'i ile ayrı thread'de çalışır
    [void]$ps.AddScript($chatWorker).AddArgument($ClaudeExe).AddArgument($arguments).AddArgument($workDir).AddArgument($message).AddArgument($ChatTimeoutMs).AddArgument($shared)
    $shown = if ($Display) { $Display } else { $message }
    $script:chatJob = @{ PS = $ps; Handle = $ps.BeginInvoke(); Question = $shown; Started = [DateTime]::Now; Edits = [bool]$AllowEdits; Shared = $shared }
    Set-Thinking $true
    $chatPoll.Start()
}

# Düşünürken tilkiye çift tıklama: gönderilen mesajı iptal eder (claude süreci ve alt süreçleri kapatılır)
function Stop-ChatMessage {
    $job = $script:chatJob
    if (-not $job -or $job.Shared.Cancel) { return }
    $job.Shared.Cancel = $true
    $procId = $job.Shared.Pid
    if ($procId) { try { & taskkill.exe /T /F /PID $procId 2>&1 | Out-Null } catch {} }
    $balloon.IsOpen = $false
}

# Arayüz thread'i sadece işin bitip bitmediğine bakar; hiç beklemez
$chatPoll = New-Object System.Windows.Threading.DispatcherTimer
$chatPoll.Interval = [TimeSpan]::FromMilliseconds(200)
$chatPoll.Add_Tick({
    $job = $script:chatJob
    if (-not $job -or -not $job.Handle.IsCompleted) { return }
    $chatPoll.Stop()
    $res = $null
    try { $res = $job.PS.EndInvoke($job.Handle) | Select-Object -First 1 } catch {}
    $job.PS.Dispose()
    $script:chatJob = $null
    Set-Thinking $false

    if ($job.Shared.Cancel) { Invoke-Surprise; Show-Balloon 'Mesaj iptal edildi.'; return }
    if (-not $res) { Show-Balloon 'Komut çalıştırılamadı.' 'Hata'; return }
    if ($res.TimedOut) { Show-Balloon "Cevap $([int]($ChatTimeoutMs / 60000)) dakika içinde gelmedi, komut durduruldu." 'Hata'; return }
    $j = $null
    try { $j = $res.Out | ConvertFrom-Json } catch {}
    if (-not $j) {
        $detail = if ($res.Err) { $res.Err.Trim() } else { $res.Out.Trim() }
        if ($detail.Length -gt 400) { $detail = $detail.Substring(0, 400) + ' …' }
        Show-Balloon "Claude Code çalıştırılamadı (çıkış kodu $($res.Code)).`n$detail" 'Hata'
        return
    }
    if ($j.session_id) { $script:chatSession = $j.session_id }
    if ($j.is_error) { Add-ChatHistory $job.Question "Hata: $($j.result)"; Show-Balloon "$($j.result)" 'Hata'; return }
    $answer = if ($j.result) { "$($j.result)" } else { '(boş cevap)' }
    Add-ChatHistory $job.Question $answer

    # Claude dosya değiştirmek istediyse: ne istediğini göster, onay sor
    $wanted = @($j.permission_denials | Where-Object { $EditToolNames -contains $_.tool_name })
    if ($wanted.Count -gt 0 -and -not $job.Edits) {
        $files = $wanted | ForEach-Object { $f = $_.tool_input.file_path; if (-not $f) { $f = $_.tool_input.notebook_path }; "• $($_.tool_name): $f" } | Select-Object -Unique
        Show-Balloon ($answer + "`n`nTilki şu dosyaları değiştirmek istiyor:`n" + ($files -join "`n")) 'Onay gerekiyor'
        $approvePanel.Visibility = 'Visible'
        Invoke-Wink
        return
    }
    Show-Balloon $answer
    Invoke-Wink
})

function Show-ChatInput {
    if ($config.Gizli) { return }
    if ($script:chatJob) {
        if (-not $script:chatJob.Shared.Cancel) { Show-Balloon 'Hâlâ düşünüyorum, biraz bekle… (İptal için bana 2 kez tıkla)' }
        return
    }
    $inputPopup.IsOpen = $true
    # Balon açıksa yazı kutusunun altına kaysın, üst üste binmesinler
    Update-BalloonOffset
    $win.Activate()
    [void]$chatInput.Dispatcher.BeginInvoke([System.Windows.Threading.DispatcherPriority]::Input,
        [Action]{ [void]$chatInput.Focus(); [void][System.Windows.Input.Keyboard]::Focus($chatInput) })
}

# Yazı + ekler birlikte gönderilir. Claude ekleri Read aracıyla açar (resimleri görerek inceler).
function Submit-ChatInput([string]$PresetText, [string]$PresetLabel) {
    if ($script:chatJob) { return }
    $text = $chatInput.Text.Trim()
    # Hızlı komutla (ör. Özetle) gelindiyse: hazır istek + kullanıcının yazdığı ek not
    if ($PresetText) {
        $note = $text
        $text = if ($note) { "$PresetText`n`nEk not: $note" } else { $PresetText }
    }
    $files = @($script:attachments | Where-Object { Test-Path $_ })
    if (-not $text -and $files.Count -eq 0) { return }
    $chatInput.Text = ''
    if ($files.Count -eq 0) { Send-ChatMessage $text; return }

    $work = [IO.Path]::GetFullPath([string]$config.CalismaKlasoru).TrimEnd('\') + '\'
    $dirs = @(); $list = @()
    foreach ($p in $files) {
        $isDir = Test-Path $p -PathType Container
        $kind = if ($isDir) { 'klasör' } elseif (Test-IsImage $p) { 'resim' } else { 'dosya' }
        $list += "- ${kind}: $p"
        # Çalışma klasörünün dışındaysa okuyabilmesi için erişim ver
        $dir = if ($isDir) { $p } else { Split-Path $p -Parent }
        if (-not ([IO.Path]::GetFullPath($dir).TrimEnd('\') + '\').StartsWith($work, [StringComparison]::OrdinalIgnoreCase)) { $dirs += $dir }
    }
    $names = ($files | ForEach-Object { Split-Path $_ -Leaf }) -join ', '
    if ($PresetLabel) {
        $display = "${PresetLabel}: $names"
    } elseif ($text) {
        $display = "$text  [ek: $names]"
    } else {
        $text = 'Şunlara bak ve ne olduklarını, ne işe yaradıklarını kısaca açıkla.'
        $display = "Bu dosyayı açıkla: $names"
    }
    $msg = "$text`n`nEklediğim dosyalar (Read aracıyla aç; resimleri görsel olarak incele):`n" + ($list -join "`n")
    $script:attachments.Clear(); Update-AttachChips
    Send-ChatMessage $msg -AddDirs ($dirs | Select-Object -Unique) -Display $display
}

$sendBtn.Add_Click({ Submit-ChatInput })
# Ctrl+V: panoda resim ya da kopyalanmış dosya varsa ek olarak eklenir; yoksa normal metin yapıştırılır
$chatInput.Add_PreviewKeyDown({
    param($sender, $e)
    if ($e.Key -ne 'V' -or -not ([System.Windows.Input.Keyboard]::Modifiers -band [System.Windows.Input.ModifierKeys]::Control)) { return }
    if ([System.Windows.Forms.Clipboard]::ContainsImage()) {
        $e.Handled = $true; [void](Add-ClipboardImage)
    } elseif ([System.Windows.Forms.Clipboard]::ContainsFileDropList()) {
        $e.Handled = $true
        foreach ($f in [System.Windows.Forms.Clipboard]::GetFileDropList()) { Add-Attachment $f }
    }
})
# Yazı kutusu kapanınca balon eski yerine döner
$inputPopup.Add_Closed({
    if ($balloon.VerticalOffset -ne 2) {
        $balloon.VerticalOffset = 2
        if ($balloon.IsOpen) { $balloon.IsOpen = $false; $balloon.IsOpen = $true }
    }
})
$chatInput.Add_KeyDown({
    param($sender, $e)
    if ($e.Key -eq 'Return') { $e.Handled = $true; Submit-ChatInput }
    elseif ($e.Key -eq 'Escape') { $e.Handled = $true; $inputPopup.IsOpen = $false }
})

# Sohbet kutusu artık çift tıklamayla açılıyor (yukarıdaki MouseLeftButtonDown); bırakma olayı
# yalnızca kutunun sürükleme işlemine geçmesin diye yakalanır.
$mascot.Add_MouseLeftButtonUp({
    param($sender, $e)
    $e.Handled = $true
})

# WPF açılır pencereleri (Popup) sahibi pencere taşınınca yerinde kalır. Tilki sürüklenince ya da
# gizlenip gösterilince yazı kutusu ve balon da onunla gitsin: ofseti değiştirip geri almak Popup'ı yeniden konumlandırır.
function Update-PopupPositions {
    foreach ($p in @($inputPopup, $balloon)) {
        if ($p.IsOpen) {
            $o = $p.HorizontalOffset
            $p.HorizontalOffset = $o + 1
            $p.HorizontalOffset = $o
        }
    }
}
$win.Add_LocationChanged({ Update-PopupPositions })
$box.Add_SizeChanged({ Update-PopupPositions })

# Başka bir pencereye geçilince yazı kutusu kapansın (konuşma balonu okunmak için açık kalır)
$win.Add_Deactivated({ $inputPopup.IsOpen = $false })

# Menüye sohbet seçenekleri (Kapat'ın üstüne)
$newChatItem = New-Object System.Windows.Controls.MenuItem
$newChatItem.Header = 'Yeni sohbet'
$newChatItem.Add_Click({ $script:chatSession = $null; $balloon.IsOpen = $false; Show-Balloon 'Yeni sohbet başladı. Bana bir şey sor!' })
$menu.Items.Insert(2, $newChatItem)
$askItem = New-Object System.Windows.Controls.MenuItem
$askItem.Header = 'Tilkiye sor...'
$askItem.Add_Click({ Show-ChatInput })
$menu.Items.Insert(2, $askItem)

# ---------- Ekstralar ----------
Add-Type -AssemblyName System.Windows.Forms, System.Drawing

# ===== Sohbet geçmişi (sohbet_gecmisi.json, son 200 kayıt) =====
$HistoryPath = Join-Path $PSScriptRoot 'sohbet_gecmisi.json'
$script:chatHistory = New-Object System.Collections.ArrayList
if (Test-Path $HistoryPath) {
    $loaded = Get-Content $HistoryPath -Raw -Encoding UTF8 | ConvertFrom-Json
    foreach ($h in @($loaded)) { if ($h) { [void]$script:chatHistory.Add($h) } }
}
function Save-ChatHistory {
    while ($script:chatHistory.Count -gt 200) { $script:chatHistory.RemoveAt(0) }
    $json = if ($script:chatHistory.Count -gt 0) { ConvertTo-Json @($script:chatHistory) -Depth 4 } else { '[]' }
    [IO.File]::WriteAllText($HistoryPath, $json, (New-Object Text.UTF8Encoding $false))
}
function Add-ChatHistory([string]$question, [string]$answer) {
    [void]$script:chatHistory.Add([pscustomobject]@{
        Zaman = [DateTime]::Now.ToString('yyyy-MM-dd HH:mm'); Klasor = [string]$config.CalismaKlasoru
        Soru = $question; Cevap = $answer })
    Save-ChatHistory
    if ($script:historyWindow -and $script:historyWindow.IsVisible) { Update-HistoryList }
}

$script:historyWindow = $null
function Update-HistoryList {
    $list = $script:historyList
    $list.Children.Clear()
    if ($script:chatHistory.Count -eq 0) {
        $t = New-Object System.Windows.Controls.TextBlock
        $t.Text = 'Henüz sohbet yok. Tilkiye tıklayıp bir şey sor!'; $t.Foreground = ConvertTo-Brush '#8A867E'; $t.Margin = '4'
        [void]$list.Children.Add($t); return
    }
    foreach ($h in $script:chatHistory) {
        $card = New-Object System.Windows.Controls.Border
        $card.Background = ConvertTo-Brush '#2B2A27'; $card.CornerRadius = 8; $card.Padding = '10,6,10,8'; $card.Margin = '0,0,0,8'
        $sp = New-Object System.Windows.Controls.StackPanel
        $meta = New-Object System.Windows.Controls.TextBlock
        $meta.Text = "$($h.Zaman)  ·  $(Split-Path $h.Klasor -Leaf)"; $meta.FontSize = 10; $meta.Foreground = ConvertTo-Brush '#8A867E'
        $q = New-Object System.Windows.Controls.TextBlock
        $q.Text = $h.Soru; $q.TextWrapping = 'Wrap'; $q.FontFamily = 'Segoe UI Semibold'; $q.Foreground = ConvertTo-Brush '#E8926F'; $q.Margin = '0,3,0,3'
        $a = New-Object System.Windows.Controls.TextBox
        $a.Text = $h.Cevap; $a.TextWrapping = 'Wrap'; $a.IsReadOnly = $true; $a.BorderThickness = 0
        $a.Background = [Windows.Media.Brushes]::Transparent; $a.Foreground = ConvertTo-Brush '#E8E4DC'
        foreach ($c in $meta, $q, $a) { [void]$sp.Children.Add($c) }
        $card.Child = $sp
        [void]$list.Children.Add($card)
    }
    $script:historyScroll.ScrollToEnd()
}
function Show-ChatHistoryWindow {
    if ($script:historyWindow -and $script:historyWindow.IsVisible) { $script:historyWindow.Activate(); return }
    $w = New-Object System.Windows.Window
    $w.Title = 'Tilki · Sohbet geçmişi'; $w.Width = 460; $w.Height = 540; $w.Topmost = $true
    $w.Background = ConvertTo-Brush '#1C1B19'; $w.WindowStartupLocation = 'CenterScreen'
    try { $w.Icon = [System.Windows.Media.Imaging.BitmapFrame]::Create([Uri](Join-Path $PSScriptRoot 'tilki.png')) } catch {}
    $dock = New-Object System.Windows.Controls.DockPanel
    $bar = New-Object System.Windows.Controls.StackPanel
    $bar.Orientation = 'Horizontal'; $bar.HorizontalAlignment = 'Right'; $bar.Margin = '10,8,10,10'
    [System.Windows.Controls.DockPanel]::SetDock($bar, 'Bottom')
    $clear = New-SmallButton 'Geçmişi temizle' '#3A3835' '#E8E4DC'
    $clear.Add_Click({
        $r = [System.Windows.MessageBox]::Show('Tüm sohbet geçmişi silinsin mi?', 'Tilki', 'YesNo', 'Question')
        if ($r -eq 'Yes') { $script:chatHistory.Clear(); Save-ChatHistory; Update-HistoryList }
    })
    $close = New-SmallButton 'Kapat' '#D97757' '#FFFFFF'
    $close.Add_Click({ $script:historyWindow.Close() })
    [void]$bar.Children.Add($clear); [void]$bar.Children.Add($close)
    $script:historyScroll = New-Object System.Windows.Controls.ScrollViewer
    $script:historyScroll.VerticalScrollBarVisibility = 'Auto'; $script:historyScroll.Padding = '10,10,10,0'
    $script:historyList = New-Object System.Windows.Controls.StackPanel
    $script:historyScroll.Content = $script:historyList
    [void]$dock.Children.Add($bar); [void]$dock.Children.Add($script:historyScroll)
    $w.Content = $dock
    $script:historyWindow = $w
    Update-HistoryList
    $w.Show()
}

# ===== Tepside simge ve Windows bildirimleri =====
$trayIcon = New-Object System.Windows.Forms.NotifyIcon
try {
    $iconBmp = New-Object System.Drawing.Bitmap (Join-Path $PSScriptRoot 'tilki.png')
    $trayIcon.Icon = [System.Drawing.Icon]::FromHandle($iconBmp.GetHicon())
} catch { $trayIcon.Icon = [System.Drawing.SystemIcons]::Information }
$trayIcon.Text = 'Claude göstergesi (çift tık: gizle/göster)'
$trayIcon.Visible = $true
$trayIcon.Add_DoubleClick({ Set-Hidden (-not $config.Gizli) })
function Show-Notification([string]$title, [string]$text, [string]$kind = 'Info') {
    $trayIcon.ShowBalloonTip(6000, $title, $text, [System.Windows.Forms.ToolTipIcon]::$kind)
}

# ===== Ek pet efektleri: ünlem, el sallama, kutlama, gerinme =====
$exclaim = New-Sprite @('X', 'X', 'X', '.', 'X') '#FFD166' 15 -4
$exclaim.Visibility = 'Hidden'
[void]$mascot.Children.Add($exclaim)
function Show-Exclaim([int]$ms = 900) {
    $exclaim.Visibility = 'Visible'
    $exclaim.BeginAnimation([Windows.UIElement]::OpacityProperty, (New-StepAnim @(@(0, 1), @($ms, 0)) ($ms + 10)))
}
# Şaşırma (mesaj iptal edilince): başının üstünde "!?", gözü fal taşı gibi açılır, geri sıçrar, titrer, ter damlası düşer
$surpriseMark = New-Sprite @('X.XXX', 'X...X', 'X..X.', '.....', 'X..X.') '#FFD166' 13 -6
$surpriseMark.Visibility = 'Hidden'
[void]$mascot.Children.Add($surpriseMark)
$sweatDrop = New-Sprite @('.X', 'XX', 'XX') '#4CC9F0' 2 2
$sweatDrop.Visibility = 'Hidden'
$sweatDrop.RenderTransform = New-Object Windows.Media.TranslateTransform
[void]$mascot.Children.Add($sweatDrop)
function Invoke-Surprise {
    Set-Sleeping $false
    $surpriseMark.Visibility = 'Visible'
    $surpriseMark.BeginAnimation([Windows.UIElement]::OpacityProperty, (New-StepAnim @(@(0, 1), @(1300, 0)) 1310))
    $winkEye.BeginAnimation([Windows.UIElement]::OpacityProperty, (New-StepAnim @(@(0, 1), @(1100, 0)) 1110))
    # Ürkerek zıplar ve geri kaçar, sonra titrer
    $mascotHop.BeginAnimation([Windows.Media.TranslateTransform]::YProperty,
        (New-StepAnim @(@(0, (-2 * $px)), @(110, (-3 * $px)), @(230, (-2 * $px)), @(340, 0)) 350))
    $mascotHop.BeginAnimation([Windows.Media.TranslateTransform]::XProperty,
        (New-StepAnim @(@(0, (-$px)), @(340, (-$px)), @(420, $px), @(500, (-$px)), @(580, $px), @(660, 0)) 670))
    $sweatDrop.Visibility = 'Visible'
    $sweatDrop.RenderTransform.BeginAnimation([Windows.Media.TranslateTransform]::YProperty,
        (New-StepAnim @(@(0, 0), @(300, $px), @(600, (2 * $px)), @(900, (3 * $px))) 1000))
    $sweatDrop.BeginAnimation([Windows.UIElement]::OpacityProperty, (New-StepAnim @(@(0, 1), @(700, 0.5), @(1000, 0)) 1010))
    $t = New-Object System.Windows.Threading.DispatcherTimer
    $t.Interval = [TimeSpan]::FromSeconds(2)
    $t.Add_Tick({ param($s, $e) $s.Stop(); Update-SleepState })
    $t.Start()
}
function Invoke-Hops([int]$count = 3) {
    $frames = @(); for ($i = 0; $i -lt $count; $i++) { $frames += , @(($i * 260), -$px); $frames += , @(($i * 260 + 130), 0) }
    $mascotHop.BeginAnimation([Windows.Media.TranslateTransform]::YProperty, (New-StepAnim $frames ($count * 260)))
}
# Uyarıda: uyuyorsa kısa süre uyanır, "!" gösterir ve zıplayarak el sallar
function Invoke-WakeWave {
    Set-Sleeping $false
    Show-Exclaim 2500
    Invoke-Hops 4
    $t = New-Object System.Windows.Threading.DispatcherTimer
    $t.Interval = [TimeSpan]::FromSeconds(4)
    $t.Add_Tick({ param($s, $e) $s.Stop(); Update-SleepState })
    $t.Start()
}
# Kutlama: renkli piksel konfeti yağar, tilki zıplar ve kalp çıkar
$ConfettiColors = @('#FF5D7A', '#FFD166', '#06D6A0', '#4CC9F0', '#D97757', '#FFFFFF')
function Invoke-Celebration {
    $rnd = New-Object System.Random
    $pieces = @()
    for ($i = 0; $i -lt 22; $i++) {
        $c = New-Pixel ($rnd.Next(-2, 40)) ($rnd.Next(-8, -2)) $ConfettiColors[$rnd.Next($ConfettiColors.Count)]
        $tt = New-Object Windows.Media.TranslateTransform
        $c.RenderTransform = $tt
        [void]$mascot.Children.Add($c)
        $start = $rnd.Next(0, 400); $frames = @()
        for ($k = 0; $k -le 12; $k++) { $frames += , @(($start + $k * 90), ($k * $px * 2)) }
        $tt.BeginAnimation([Windows.Media.TranslateTransform]::YProperty, (New-StepAnim $frames ($start + 13 * 90)))
        $c.BeginAnimation([Windows.UIElement]::OpacityProperty, (New-StepAnim @(@(0, 1), @(($start + 900), 0.6), @(($start + 1150), 0)) ($start + 1200)))
        $pieces += $c
    }
    Invoke-Hops 3; Show-Heart
    $cleanup = New-Object System.Windows.Threading.DispatcherTimer
    $cleanup.Interval = [TimeSpan]::FromSeconds(2)
    $cleanup.Tag = $pieces
    $cleanup.Add_Tick({ param($s, $e) $s.Stop(); foreach ($pc in $s.Tag) { $mascot.Children.Remove($pc) } })
    $cleanup.Start()
}
# Gerinme / esneme: tilki tabanından 1-2 piksel uzayıp kısalır
$stretch = New-Object Windows.Media.ScaleTransform 1, 1, (17 * $px / 2), (17 * $px)
$mascotGroup.Children.Insert(0, $stretch)
function Invoke-Stretch {
    $stretch.BeginAnimation([Windows.Media.ScaleTransform]::ScaleYProperty,
        (New-StepAnim @(@(0, 1.06), @(250, 1.12), @(900, 1.06), @(1100, 1)) 1150))
}

# ===== Kullanım geçmişi (kullanim_gecmisi.csv) ve grafikli bilgi kutusu =====
$UsageLogPath = Join-Path $PSScriptRoot 'kullanim_gecmisi.csv'
$script:usageLog = New-Object System.Collections.ArrayList
if (Test-Path $UsageLogPath) {
    $cut = [DateTime]::Now.AddDays(-7)
    foreach ($line in Get-Content $UsageLogPath -Encoding UTF8) {
        $f = $line -split ';'
        if ($f.Count -ge 3) {
            $t = [DateTime]::MinValue
            if ([DateTime]::TryParse($f[0], [Globalization.CultureInfo]::InvariantCulture, 'None', [ref]$t) -and $t -gt $cut) {
                [void]$script:usageLog.Add([pscustomobject]@{ T = $t; S = [int]$f[1]; W = [int]$f[2] })
            }
        }
    }
    # Eski kayıtları dosyadan da at
    $script:usageLog | ForEach-Object { '{0};{1};{2}' -f $_.T.ToString('s'), $_.S, $_.W } | Set-Content $UsageLogPath -Encoding UTF8
}
function Add-UsagePoint([int]$s, [int]$w) {
    $last = if ($script:usageLog.Count) { $script:usageLog[$script:usageLog.Count - 1] } else { $null }
    $now = [DateTime]::Now
    # Değer değiştiyse ya da son kayıttan 10 dk geçtiyse kaydet
    if ($last -and $last.S -eq $s -and $last.W -eq $w -and ($now - $last.T).TotalMinutes -lt 10) { return }
    [void]$script:usageLog.Add([pscustomobject]@{ T = $now; S = $s; W = $w })
    Add-Content $UsageLogPath ('{0};{1};{2}' -f $now.ToString('s'), $s, $w) -Encoding UTF8
}
function New-UsageTooltip([string]$text) {
    $sp = New-Object System.Windows.Controls.StackPanel
    $tb = New-Object System.Windows.Controls.TextBlock; $tb.Text = $text
    [void]$sp.Children.Add($tb)
    $from = [DateTime]::Now.AddHours(-24)
    $pts = @($script:usageLog | Where-Object { $_.T -ge $from })
    if ($pts.Count -lt 2) { return $sp }
    $gw = 240; $gh = 60
    $cv = New-Object System.Windows.Controls.Canvas
    $cv.Width = $gw; $cv.Height = $gh; $cv.Margin = '0,8,0,2'
    $cv.Background = ConvertTo-Brush '#14000000'
    foreach ($lvl in 0, 50, 100) {
        $ln = New-Object System.Windows.Shapes.Line
        $ln.X1 = 0; $ln.X2 = $gw; $ln.Y1 = $gh - $gh * $lvl / 100; $ln.Y2 = $ln.Y1
        $ln.Stroke = ConvertTo-Brush '#30808080'; $ln.StrokeThickness = 1
        [void]$cv.Children.Add($ln)
    }
    foreach ($series in @(@{ Key = 'S'; Color = '#D97757' }, @{ Key = 'W'; Color = '#6C8EBF' })) {
        $pl = New-Object System.Windows.Shapes.Polyline
        $pl.Stroke = ConvertTo-Brush $series.Color; $pl.StrokeThickness = 2
        foreach ($pt in $pts) {
            $x = $gw * ($pt.T - $from).TotalMinutes / (24 * 60)
            $y = $gh - $gh * (100 - [double]$pt.($series.Key)) / 100   # kayıt kalanı tutar; grafik kullanılanı çizer
            $pl.Points.Add((New-Object System.Windows.Point $x, $y))
        }
        [void]$cv.Children.Add($pl)
    }
    [void]$sp.Children.Add($cv)
    $legend = New-Object System.Windows.Controls.TextBlock
    $legend.FontSize = 10
    $legend.Inlines.Add((New-Object System.Windows.Documents.Run '■ 5 saatlik  ' -Property @{ Foreground = (ConvertTo-Brush '#D97757') }))
    $legend.Inlines.Add((New-Object System.Windows.Documents.Run '■ haftalık  ' -Property @{ Foreground = (ConvertTo-Brush '#6C8EBF') }))
    $legend.Inlines.Add((New-Object System.Windows.Documents.Run '· kullanılan %, son 24 saat'))
    [void]$sp.Children.Add($legend)
    $sp
}

# ===== Gösterge her güncellendiğinde: uyarı, kutlama, geçmiş =====
$script:prevRem = @{}
$script:warned = @{}
$RowNames = @{ Session = '5 saatlik'; Weekly = 'Haftalık' }
function Invoke-UsageHooks($usage, [string]$tipText) {
    $vals = @{}
    foreach ($key in 'Session', 'Weekly') {
        $u = $usage[$key]
        if (-not $u) { continue }
        $rem = [int][Math]::Round($u.Remaining * 100)
        $vals[$key] = $rem
        $prev = $script:prevRem[$key]
        # %20'nin altına inince: bu sıfırlanma dönemi için bir kez uyar
        $warnKey = "$key|$($u.Reset)"
        if ($rem -le 20 -and -not $script:warned[$warnKey] -and ($null -eq $prev -or $prev -gt 20)) {
            $script:warned[$warnKey] = $true
            Show-Notification "$($RowNames[$key]) limit azaldı" "%$rem kaldı. Sıfırlanmaya $(Format-Left $u.Reset) var." 'Warning'
            Invoke-WakeWave
        }
        # Limit yenilendi: kutla
        if ($null -ne $prev -and $prev -lt 90 -and $rem -ge 99) {
            Show-Notification "$($RowNames[$key]) limit yenilendi" 'Kullanım hakkın yeniden dolu!' 'Info'
            Invoke-Celebration
        }
        $script:prevRem[$key] = $rem
    }
    if ($vals.Count -eq 2) { Add-UsagePoint $vals.Session $vals.Weekly }
    $box.ToolTip = New-UsageTooltip $tipText
}

# ===== Dosya sürükle-bırak: tilkinin üstüne bırakılan dosyayı açıklar =====
$box.AllowDrop = $true
$box.Add_DragEnter({
    param($s, $e)
    if ($e.Data.GetDataPresent([System.Windows.DataFormats]::FileDrop)) { $e.Effects = 'Copy'; Show-Exclaim 600 } else { $e.Effects = 'None' }
    $e.Handled = $true
})
$box.Add_DragOver({ param($s, $e) $e.Effects = if ($e.Data.GetDataPresent([System.Windows.DataFormats]::FileDrop)) { 'Copy' } else { 'None' }; $e.Handled = $true })
$box.Add_Drop({
    param($s, $e)
    $paths = @($e.Data.GetData([System.Windows.DataFormats]::FileDrop))
    if (-not $paths) { return }
    if ($script:chatJob) { Show-Balloon 'Hâlâ düşünüyorum, biraz bekle…'; return }
    Set-Active
    # Hemen göndermez: ek olarak ekler, yazı kutusunu açar. Mesajı yazıp Enter'a bas
    # (boş bırakıp Enter'a basarsan dosyayı açıklar).
    foreach ($p in $paths) { Add-Attachment ([string]$p) }
    Show-ChatInput
})

# ===== Çalışma klasörü seçimi =====
function Select-WorkFolder {
    $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
    $dlg.Description = 'Tilkinin çalışacağı klasörü seç'
    $dlg.SelectedPath = [string]$config.CalismaKlasoru
    $dlg.ShowNewFolderButton = $false
    if ($dlg.ShowDialog() -eq 'OK' -and $dlg.SelectedPath) {
        $config.CalismaKlasoru = $dlg.SelectedPath; Save-Config
        $script:chatSession = $null   # sohbet klasöre bağlı; yeni klasörde yeni sohbet
        Show-Balloon "Artık şu klasörde çalışıyorum:`n$($dlg.SelectedPath)"
    }
}

# ===== Kısayol tuşu: Ctrl+Alt+Space sohbeti açar/kapatır =====
Add-Type -ReferencedAssemblies ([System.Windows.Interop.HwndSource].Assembly.Location), ([System.Windows.Media.Visual].Assembly.Location), ([System.Windows.Threading.Dispatcher].Assembly.Location), 'System.Xaml' -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
using System.Windows.Interop;
public class TilkiHotKey : IDisposable {
    [DllImport("user32.dll")] static extern bool RegisterHotKey(IntPtr hWnd, int id, uint mods, uint vk);
    [DllImport("user32.dll")] static extern bool UnregisterHotKey(IntPtr hWnd, int id);
    const int WM_HOTKEY = 0x0312; const int ID = 0x7A11;
    IntPtr hwnd; HwndSource src;
    public bool Registered { get; private set; }
    public event EventHandler Pressed;
    public TilkiHotKey(IntPtr handle, uint mods, uint vk) {
        hwnd = handle; src = HwndSource.FromHwnd(handle); src.AddHook(Hook);
        Registered = RegisterHotKey(handle, ID, mods, vk);
    }
    IntPtr Hook(IntPtr h, int msg, IntPtr w, IntPtr l, ref bool handled) {
        if (msg == WM_HOTKEY && w.ToInt32() == ID) { handled = true; var p = Pressed; if (p != null) p(this, EventArgs.Empty); }
        return IntPtr.Zero;
    }
    public void Dispose() { if (Registered) UnregisterHotKey(hwnd, ID); src.RemoveHook(Hook); }
}
'@
$script:hotKey = $null
$script:hotKeyName = $null
# Sırayla denenir; başka program kullanıyorsa sonrakine geçilir (Claude masaüstü uygulaması Ctrl+Alt+Space kullanabilir)
# 0x0001 Alt, 0x0002 Ctrl, 0x4000 basılı tutunca tekrarlama
$HotKeyOptions = @(
    @{ Name = 'Ctrl+Alt+Space'; Mods = 0x4003; Vk = 0x20 },
    @{ Name = 'Ctrl+Alt+F';     Mods = 0x4003; Vk = 0x46 },
    @{ Name = 'Ctrl+Alt+K';     Mods = 0x4003; Vk = 0x4B }
)
$win.Add_SourceInitialized({
    $h = (New-Object System.Windows.Interop.WindowInteropHelper $win).Handle
    foreach ($opt in $HotKeyOptions) {
        $hk = New-Object TilkiHotKey $h, ([uint32]$opt.Mods), ([uint32]$opt.Vk)
        if ($hk.Registered) { $script:hotKey = $hk; $script:hotKeyName = $opt.Name; break }
        $hk.Dispose()
    }
    if (-not $script:hotKey) {
        Show-Notification 'Kısayol tuşu alınamadı' 'Denenen tuşların hepsi başka programlar tarafından kullanılıyor.' 'Warning'
        return
    }
    $chatInput.ToolTip = "Enter: gönder · Esc: kapat · Kısayol: $($script:hotKeyName)"
    $hkItem = New-Object System.Windows.Controls.MenuItem
    $hkItem.Header = "Kısayol: $($script:hotKeyName)"; $hkItem.IsEnabled = $false
    $menu.Items.Insert(0, $hkItem)
    $script:hotKey.Add_Pressed({
        Set-Active
        if ($config.Gizli) { Set-Hidden $false }
        if ($inputPopup.IsOpen) { $inputPopup.IsOpen = $false } else { Show-ChatInput }
    })
})

# ===== Boşta kalınca uyuma, fare yaklaşınca uyanma =====
$IdleMinutes = 10
$script:lastActive = [DateTime]::Now
$script:mouseNear = $false
function Set-Active {
    $script:lastActive = [DateTime]::Now
    if ($script:idleSleep) { $script:idleSleep = $false; Update-SleepState; Show-Exclaim 900; Invoke-Hops 1 }
}
$mascot.Add_PreviewMouseLeftButtonDown({ Set-Active })
$mouseTimer = New-Object System.Windows.Threading.DispatcherTimer
$mouseTimer.Interval = [TimeSpan]::FromMilliseconds(300)
$mouseTimer.Add_Tick({
    if ($config.Gizli -or -not $win.IsVisible) { return }
    try {
        $c = $mascot.PointToScreen((New-Object System.Windows.Point (17 * $px / 2), (17 * $px / 2)))
        $m = [System.Windows.Forms.Cursor]::Position
        $near = [Math]::Sqrt([Math]::Pow($m.X - $c.X, 2) + [Math]::Pow($m.Y - $c.Y, 2)) -lt 150
    } catch { return }
    if ($near -and -not $script:mouseNear) { Set-Active }   # fare yaklaştı: uyanır, "!" ile kulak diker
    $script:mouseNear = $near
    if ($near) { $script:lastActive = [DateTime]::Now }
    $busy = $script:chatJob -or $inputPopup.IsOpen -or $balloon.IsOpen
    if (-not $script:idleSleep -and -not $busy -and ([DateTime]::Now - $script:lastActive).TotalMinutes -ge $IdleMinutes) {
        $script:idleSleep = $true; Update-SleepState
    }
})
$mouseTimer.Start()

# ===== Saate göre davranış: sabah gerinir, gece esneyip uyumanı söyler (günde/gecede bir kez) =====
$script:lastMorning = ''
$script:lastNight = ''
$clockTimer = New-Object System.Windows.Threading.DispatcherTimer
$clockTimer.Interval = [TimeSpan]::FromMinutes(1)
$clockTimer.Add_Tick({
    $now = [DateTime]::Now
    if ($config.Gizli -or $script:chatJob -or $balloon.IsOpen -or $inputPopup.IsOpen) { return }
    $today = $now.ToString('yyyy-MM-dd')
    if ($now.Hour -ge 6 -and $now.Hour -lt 11 -and $script:lastMorning -ne $today) {
        $script:lastMorning = $today
        Invoke-Stretch; Show-Balloon 'Günaydın! *gerinir* Bugün ne yapıyoruz?'
    }
    # Gece: 23:00-04:59 arası, o gece için bir kez (gece yarısından sonrası önceki günün gecesi sayılır)
    $nightKey = if ($now.Hour -lt 5) { $now.AddDays(-1).ToString('yyyy-MM-dd') } else { $today }
    if (($now.Hour -ge 23 -or $now.Hour -lt 5) -and $script:lastNight -ne $nightKey) {
        $script:lastNight = $nightKey
        Invoke-Stretch; Show-Balloon 'Haaah… *esner* Saat epey geç oldu. Artık uyusan mı?'
    }
})
$clockTimer.Start()

# ===== Tilkiyi besleme (küçük oyun) =====
# Tokluk barı 6 saatte %100'den %0'a yavaş yavaş iner (gün içinde de acıksın diye). Her yaban mersini +%25 doldurur.
# Spam olmasın diye: tilki ancak barda bir yaban mersinilik boşluk varken (tokluk <= %75) yiyebilir.
# Bar tam doluyken bir sonraki yaban mersini için yaklaşık 6 saat beklenir.
$FeedBtn    = $win.FindName('FeedBtn')
$FeedIcon   = $win.FindName('FeedIcon')
$HungerBar  = $win.FindName('HungerBar')
$HungerFill = $win.FindName('HungerFill')
$HungerBarWidth = 30
$HungerHours = 6
$FeedAmount = 0.25

# Not: PowerShell'de anahtarlar büyük/küçük harf duyarsız; her renk için ayrı harf kullan (B ve b aynı sayılır)
# Tilkiyle aynı tarz: siyah dış çizgi, 3 tonlu gölgeleme. 13x12 piksel, üç yaban mersini salkımı + iki yaprak
# K: dış çizgi · B: mavi · H: ışık · D: gölge · C: taç · G: yaprak · F: koyu yaprak
$BerryPalette = @{ K = '#000000'; B = '#3D6BE0'; H = '#8DB0FF'; D = '#243F9E'; C = '#1A2A66'; G = '#6CC24A'; F = '#3A8A2E' }
$BerryMap = @(
    '.KKK.....KKK.',
    'KGGGKK.KKGGGK',
    '.KFGGGKGGGFK.',
    '..KKKFKFKKK..',
    '.KHBBK.KHBBK.',
    'KHBCBKKKBCBBK',
    'KHBBKHBBKBBDK',
    'KBBKHBCBBKDDK',
    '.KBKHBBBDKDK.',
    '..KKBBBDDKK..',
    '....KBDDK....',
    '.....KKK.....'
)
for ($y = 0; $y -lt $BerryMap.Count; $y++) {
    for ($x = 0; $x -lt $BerryMap[$y].Length; $x++) {
        $ch = [string]$BerryMap[$y][$x]
        if ($ch -ne '.') { [void]$FeedIcon.Children.Add((New-Pixel $x $y $BerryPalette[$ch])) }
    }
}

function ConvertTo-LocalTime($v) {
    if ($v -is [DateTime]) { return $v.ToLocalTime() }
    $t = [DateTime]::MinValue
    if ($v -and [DateTime]::TryParse("$v", [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::RoundtripKind, [ref]$t)) { return $t.ToLocalTime() }
    $null
}
if (-not (ConvertTo-LocalTime $config.TokZaman)) { $config.TokZaman = [DateTime]::Now.ToString('o'); Save-Config }

function Get-Fullness {
    $since = ConvertTo-LocalTime $config.TokZaman
    $hours = if ($since) { ([DateTime]::Now - $since).TotalHours } else { 0 }
    [Math]::Min(1.0, [Math]::Max(0.0, [double]$config.Tokluk - $hours / $HungerHours))
}
# Barda bir yaban mersinilik yer açıldı mı?
function Test-CanEat([double]$f) { $f -le (1.0 - $FeedAmount) + 0.0001 }
# Tekrar yiyebilmesi için kalan süre (bar %75'e inene kadar)
function Format-WaitTime([double]$f) {
    $h = ($f - (1.0 - $FeedAmount)) * $HungerHours
    if ($h -le 0) { return 'şimdi' }
    $ts = [TimeSpan]::FromHours($h)
    if ($ts.TotalMinutes -lt 1) { return '1 dk' }
    if ($ts.TotalHours -ge 1) { return "$([int][Math]::Floor($ts.TotalHours)) sa $($ts.Minutes) dk" }
    "$([int][Math]::Ceiling($ts.TotalMinutes)) dk"
}

$script:hungerWarned = $false
function Update-Hunger {
    $f = Get-Fullness
    $HungerFill.BeginAnimation([System.Windows.FrameworkElement]::WidthProperty,
        (New-Anim $null ([Math]::Max([double]0, $HungerBarWidth * $f)) 500))
    $canEat = Test-CanEat $f
    $tip = "Tokluk: %$([int][Math]::Round($f * 100))"
    if ($f -lt 0.25) { $tip += "`nTilki acıktı!" }
    if ($canEat) {
        $FeedBtn.ToolTip = "Tilkiyi besle (+%$([int]($FeedAmount * 100)))`n$tip"
    } else {
        $FeedBtn.ToolTip = "Tilki tok`n$tip`nTekrar yiyebilmesine: $(Format-WaitTime $f)"
    }
    $HungerBar.ToolTip = $tip
    # Tokken düğmedeki yaban mersini soluk; bar yeterince inince canlanır
    if (-not $script:eating) {
        $FeedIcon.BeginAnimation([Windows.UIElement]::OpacityProperty, $null)
        $FeedIcon.Opacity = if ($canEat) { 1 } else { 0.35 }
    }
    # Acıkınca bir kez haber verir
    if ($f -lt 0.25 -and -not $script:hungerWarned -and $win.IsVisible -and -not $config.Gizli -and -not $script:chatJob -and -not $balloon.IsOpen) {
        $script:hungerWarned = $true
        Show-Exclaim 1500
        Show-Balloon 'Karnım acıktı… Bana yaban mersini verir misin?'
    }
    if ($f -ge 0.25) { $script:hungerWarned = $false }
}

# ----- Yeme animasyonu -----
# Düğmeden tek bir yaban mersini kavis çizerek tilkinin ağzına uçar, tilki çiğner, kırıntılar dökülür.
# Koordinatlar tilki kanvasına göre DIP (piksel = $px). Düğme tilkinin solunda: genişlik 32 + boşluk 7.
$FoodMap = @('.KKK.', 'KHBBK', 'KBCBK', 'KBBDK', '.KKK.')
$foodSprite = New-Object System.Windows.Controls.Canvas
for ($y = 0; $y -lt $FoodMap.Count; $y++) {
    for ($x = 0; $x -lt 5; $x++) {
        $ch = [string]$FoodMap[$y][$x]
        if ($ch -ne '.') { [void]$foodSprite.Children.Add((New-Pixel $x $y $BerryPalette[$ch])) }
    }
}
$foodSprite.Opacity = 0
$foodSprite.RenderTransform = New-Object Windows.Media.TranslateTransform
[void]$mascot.Children.Add($foodSprite)
# Ağızdan dökülen mavi kırıntılar
$crumbs = New-Object System.Windows.Controls.Canvas
[void]$crumbs.Children.Add((New-Pixel 5 11 $BerryPalette.B))
[void]$crumbs.Children.Add((New-Pixel 10 10 $BerryPalette.H))
[void]$crumbs.Children.Add((New-Pixel 8 12 $BerryPalette.D))
$crumbs.Opacity = 0
$crumbs.RenderTransform = New-Object Windows.Media.TranslateTransform
[void]$mascot.Children.Add($crumbs)

$script:eating = $false
function Invoke-EatAnimation([scriptblock]$after) {
    $script:eating = $true
    $step = 80
    # Kavisli uçuş: düğmeden yukarı çıkıp ağza iner (kesikli, piksel piksel)
    $xs = @(-28, -22, -16, -10, -4, 2, 8)
    $ys = @(14, 6, 2, 0, 2, 8, 14)
    $fx = @(); $fy = @()
    for ($i = 0; $i -lt $xs.Count; $i++) { $fx += , @(($i * $step), $xs[$i]); $fy += , @(($i * $step), $ys[$i]) }
    $fly = $xs.Count * $step
    $foodSprite.RenderTransform.BeginAnimation([Windows.Media.TranslateTransform]::XProperty, (New-StepAnim $fx $fly))
    $foodSprite.RenderTransform.BeginAnimation([Windows.Media.TranslateTransform]::YProperty, (New-StepAnim $fy $fly))
    $foodSprite.BeginAnimation([Windows.UIElement]::OpacityProperty, (New-StepAnim @(@(0, 1), @($fly, 0)) ($fly + 10)))
    # Düğmede kısa "basılma" efekti (sonrasını Update-Hunger belirler)
    $FeedIcon.BeginAnimation([Windows.UIElement]::OpacityProperty, (New-StepAnim @(@(0, 0.4), @(120, 1)) 130))

    # Çiğneme: 3 kez aşağı yukarı
    $chew = @(); for ($i = 0; $i -lt 3; $i++) { $chew += , @(($fly + $i * 220), $px); $chew += , @(($fly + $i * 220 + 110), 0) }
    $mascotHop.BeginAnimation([Windows.Media.TranslateTransform]::YProperty, (New-StepAnim $chew ($fly + 3 * 220)))
    # Kırıntılar çiğnerken aşağı düşüp kaybolur
    $cy = New-StepAnim @(@(0, 0), @(150, $px), @(300, (2 * $px)), @(450, (3 * $px))) 600
    $cy.BeginTime = [TimeSpan]::FromMilliseconds($fly + 100)
    $crumbs.RenderTransform.BeginAnimation([Windows.Media.TranslateTransform]::YProperty, $cy)
    $co = New-StepAnim @(@(0, 1), @(300, 0.6), @(500, 0)) 510
    $co.BeginTime = [TimeSpan]::FromMilliseconds($fly + 100)
    $crumbs.BeginAnimation([Windows.UIElement]::OpacityProperty, $co)

    # Bitince: kalp, balon vb.
    $t = New-Object System.Windows.Threading.DispatcherTimer
    $t.Interval = [TimeSpan]::FromMilliseconds($fly + 3 * 220 + 50)
    $t.Tag = $after
    $t.Add_Tick({ param($s, $e) $s.Stop(); $script:eating = $false; & $s.Tag })
    $t.Start()
}

function Invoke-Feed {
    if ($script:eating) { return }
    Set-Active
    $f = Get-Fullness
    if (-not (Test-CanEat $f)) {
        # Tok: başını iki yana sallar
        $mascotHop.BeginAnimation([Windows.Media.TranslateTransform]::XProperty,
            (New-StepAnim @(@(0, -$px), @(120, $px), @(240, -$px), @(360, 0)) 370))
        Show-Balloon "Tokum, teşekkürler! Biraz acıkınca gel ($(Format-WaitTime $f) sonra)."
        return
    }
    $new = [Math]::Min(1.0, $f + $FeedAmount)
    $config.Tokluk = $new
    $config.TokZaman = [DateTime]::Now.ToString('o')
    Save-Config
    $balloon.IsOpen = $false
    $script:lastMeal = @{ Full = ($new -ge 0.999); Hungry = ($f -lt 0.25); CanMore = (Test-CanEat $new) }
    Invoke-EatAnimation {
        Update-Hunger
        if ($script:lastMeal.Full) {
            Invoke-Celebration
            Show-Balloon 'Karnım tıka basa doydu, çok mutluyum! ❤'
        } elseif ($script:lastMeal.CanMore) {
            Invoke-Hops 2; Show-Heart
            $m = if ($script:lastMeal.Hungry) { 'Ohh, çok açtım! Bir tane daha alabilir miyim?' } else { 'Mmm, yaban mersini! Bir tane daha olur mu?' }
            Show-Balloon $m
        } else {
            Invoke-Hops 2; Show-Heart
            Show-Balloon 'Mmm, nefisti! Şimdilik tokum.'
        }
    }
}

$FeedBtn.Add_MouseLeftButtonDown({ param($s, $e) $e.Handled = $true })   # kutu sürüklemesine geçmesin
$FeedBtn.Add_MouseLeftButtonUp({ param($s, $e) $e.Handled = $true; Invoke-Feed })
$FeedBtn.Add_MouseEnter({ $FeedBtn.Background = ConvertTo-Brush '#86552B' })
$FeedBtn.Add_MouseLeave({ $FeedBtn.Background = ConvertTo-Brush '#6B4220' })

$hungerTimer = New-Object System.Windows.Threading.DispatcherTimer
$hungerTimer.Interval = [TimeSpan]::FromSeconds(30)
$hungerTimer.Add_Tick({ Update-Hunger })
$hungerTimer.Start()
Update-Hunger

$feedItem = New-Object System.Windows.Controls.MenuItem
$feedItem.Header = 'Tilkiyi besle'
$feedItem.Add_Click({ Invoke-Feed })
$menu.Items.Insert(2, $feedItem)

# ===== Menü ekleri ve kapanışta temizlik =====
$historyItem = New-Object System.Windows.Controls.MenuItem
$historyItem.Header = 'Sohbet geçmişi'
$historyItem.Add_Click({ Show-ChatHistoryWindow })
$menu.Items.Insert(2, $historyItem)
$folderItem = New-Object System.Windows.Controls.MenuItem
$folderItem.Header = 'Çalışma klasörü...'
$folderItem.Add_Click({ Select-WorkFolder })
$menu.Items.Insert(2, $folderItem)

$win.Add_Closed({
    if ($script:hotKey) { $script:hotKey.Dispose() }
    $trayIcon.Visible = $false; $trayIcon.Dispose()
    if ($script:historyWindow) { $script:historyWindow.Close() }
})

# ---------- Açılış ----------
$win.Add_Loaded({
    if ($config.Left -lt 0) {
        $win.Left = ([System.Windows.SystemParameters]::PrimaryScreenWidth - $win.ActualWidth) / 2
    } else { $win.Left = $config.Left }
    if ($config.Gizli) {
        $box.Opacity = 0; $chevRot.Angle = 180
        $win.Top = Get-HiddenTop
    } else {
        $win.Top = [double]$config.Top - 20
        Move-WindowTop ([double]$config.Top) 450
    }
    $win.BeginAnimation([Windows.UIElement]::OpacityProperty, (New-Anim 0 1 450))
})

# canli.json değişince hemen, ayrıca her 30 saniyede bir (geri sayım için) yenile
$timer = New-Object System.Windows.Threading.DispatcherTimer
$timer.Interval = [TimeSpan]::FromSeconds(30)
$timer.Add_Tick({ Update-View })
$timer.Start()

$script:lastStamp = $null
$watch = New-Object System.Windows.Threading.DispatcherTimer
$watch.Interval = [TimeSpan]::FromSeconds(2)
$watch.Add_Tick({
    $s = (Get-Item $LivePath).LastWriteTimeUtc
    if ($s -ne $script:lastStamp) { $script:lastStamp = $s; Update-View }
})
$watch.Start()

Update-View
[void]$win.ShowDialog()
