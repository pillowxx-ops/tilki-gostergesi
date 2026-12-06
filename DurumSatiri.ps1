# Claude Code durum satırı (statusline) betiği.
# Claude Code her güncellemede oturum bilgisini JSON olarak buraya gönderir.
# Bu betik veriyi canli.json dosyasına kaydeder (gösterge oradan okur) ve kısa bir durum satırı yazar.

[Console]::InputEncoding  = [Text.Encoding]::UTF8
[Console]::OutputEncoding = [Text.Encoding]::UTF8
$raw = [Console]::In.ReadToEnd()
$out = Join-Path $PSScriptRoot 'canli.json'

try {
    $j = $raw | ConvertFrom-Json

    # Sunucu bazen bir limit penceresini (ör. five_hour) göndermiyor. O zaman önceki kayıttaki değer korunur;
    # sıfırlanma zamanı geçmişse gösterge bunu zaten "sıfırlandı" (%0 kullanılmış) olarak gösterir.
    if (Test-Path $out) {
        try {
            $old = (Get-Content $out -Raw -Encoding UTF8 | ConvertFrom-Json).veri.rate_limits
            if ($old) {
                if (-not $j.rate_limits) { $j | Add-Member -NotePropertyName rate_limits -NotePropertyValue ([pscustomobject]@{}) -Force }
                foreach ($key in 'five_hour', 'seven_day') {
                    if (-not $j.rate_limits.$key -and $old.$key) {
                        $j.rate_limits | Add-Member -NotePropertyName $key -NotePropertyValue $old.$key -Force
                    }
                }
            }
        } catch {}
    }

    $stamped = [pscustomobject]@{ kaydedildi = [DateTime]::UtcNow.ToString('o'); veri = $j }
    [IO.File]::WriteAllText($out, ($stamped | ConvertTo-Json -Depth 20), (New-Object Text.UTF8Encoding $false))

    $parts = @()
    if ($j.model.display_name) { $parts += $j.model.display_name }
    $rl = $j.rate_limits
    if ($rl) {
        if ($null -ne $rl.five_hour.used_percentage) { $parts += ('Oturum %{0:0}' -f $rl.five_hour.used_percentage) }
        if ($null -ne $rl.seven_day.used_percentage) { $parts += ('Hafta %{0:0}' -f $rl.seven_day.used_percentage) }
    }
    $parts -join ' | '
} catch {
    [IO.File]::WriteAllText($out, $raw)
    'Claude'
}
