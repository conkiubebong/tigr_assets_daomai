# Build-time converter: the first-party DaoMai SVG asset sets -> generated Tigr
# draw functions for DaoMaiUI. Parses the small SVG subset the sets use
# (path M/L/H/V/Q/T/C/S/A/Z absolute+relative, circle, ellipse, rect, and the
# translate/scale group transform + the rotate transform on emoji ellipses),
# tessellates every curve/arc to short line segments, and emits one draw
# function per asset plus a name->drawer dispatch.
#
#   powershell -NoProfile -ExecutionPolicy Bypass -File tools\svg_to_tigr.ps1
#
# Reads  assets_daomai/resources/{icons,emoji}/*.svg
# Writes assets_daomai/_icons.tg and assets_daomai/_emoji.tg (committed source).
# Coordinates are emitted as viewBox-units * 256 (a fixed-point the runtime
# helpers in _render.tg scale to the requested pixel size at draw time).

$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent $PSScriptRoot
$Sub = Join-Path $Root 'assets_daomai'
$IconDir = Join-Path $Sub 'resources\icons'
$EmojiDir = Join-Path $Sub 'resources\emoji'
$Utf8 = New-Object Text.UTF8Encoding $false

$QSEG = 10        # segments per quadratic bezier
$CSEG = 12        # segments per cubic bezier
$ELLSEG = 44      # segments per filled ellipse/circle-as-polygon
$ARCSTEP = 15.0   # degrees per arc segment

# ---------------------------------------------------------------- helpers ---
function U([double]$v) { return [int][math]::Round($v * 256.0) }   # viewBox unit -> fixed 24.8-of-unit

function Ident([string]$name) { return ($name -replace '[^A-Za-z0-9]', '_') }

function Parse-Color([string]$s) {
    # "#RRGGBB" -> 0xFFRRGGBB literal string. "#RGB" expanded. Others -> white.
    $s = $s.Trim()
    if ($s -match '^#([0-9A-Fa-f]{6})$') { return '0xFF' + $Matches[1].ToUpper() }
    if ($s -match '^#([0-9A-Fa-f]{3})$') {
        $h = $Matches[1]; $r = "$($h[0])$($h[0])"; $g = "$($h[1])$($h[1])"; $b = "$($h[2])$($h[2])"
        return ('0xFF' + ($r + $g + $b).ToUpper())
    }
    return '0xFFFFFFFF'
}

function Attr([string]$tag, [string]$name) {
    $m = [regex]::Match($tag, [regex]::Escape($name) + '\s*=\s*"([^"]*)"')
    if ($m.Success) { return $m.Groups[1].Value }
    return ''
}

# Affine state: x' = a*x + e, y' = d*y + f  (translate + uniform/axis scale; no rotation in groups).
function New-Xform() { return @{ a = 1.0; d = 1.0; e = 0.0; f = 0.0; s = 1.0 } }

function Parse-GroupXform([string]$t) {
    $xf = New-Xform
    $tx = 0.0; $ty = 0.0; $sx = 1.0; $sy = 1.0
    $m = [regex]::Match($t, 'translate\(\s*([-0-9.eE]+)[\s,]+([-0-9.eE]+)\s*\)')
    if ($m.Success) { $tx = [double]$m.Groups[1].Value; $ty = [double]$m.Groups[2].Value }
    $m = [regex]::Match($t, 'scale\(\s*([-0-9.eE]+)(?:[\s,]+([-0-9.eE]+))?\s*\)')
    if ($m.Success) { $sx = [double]$m.Groups[1].Value; if ($m.Groups[2].Success) { $sy = [double]$m.Groups[2].Value } else { $sy = $sx } }
    $xf.a = $sx; $xf.d = $sy; $xf.e = $tx; $xf.f = $ty; $xf.s = ($sx + $sy) / 2.0
    return $xf
}

function Apply-X($xf, [double]$x) { return $xf.a * $x + $xf.e }
function Apply-Y($xf, [double]$y) { return $xf.d * $y + $xf.f }

# ------------------------------------------------------------ path parser ---
function Tokenize-Path([string]$d) {
    $toks = New-Object System.Collections.Generic.List[string]
    foreach ($m in [regex]::Matches($d, '([MmLlHhVvQqTtCcSsAaZz])|(-?\d*\.?\d+(?:[eE][-+]?\d+)?)')) {
        $toks.Add($m.Value)
    }
    return $toks
}

# Returns list of subpaths: @{ closed=bool; pts=List[double](x0,y0,...) } in user coords (pre-xform).
function Parse-Path([string]$d) {
    $toks = Tokenize-Path $d
    $n = $toks.Count
    $i = 0
    $subs = New-Object System.Collections.Generic.List[object]
    $cur = $null
    $cx = 0.0; $cy = 0.0; $sx = 0.0; $sy = 0.0
    $pcx = 0.0; $pcy = 0.0            # previous control point (for T/S reflection)
    $lastCmd = ''

    while ($i -lt $n) {
        $t = $toks[$i]
        $cmd = ''
        if ($t -match '^[A-Za-z]$') { $cmd = $t; $i++ }
        else { $cmd = $lastCmd; if ($cmd -eq 'M') { $cmd = 'L' } elseif ($cmd -eq 'm') { $cmd = 'l' } }
        $rel = ($cmd -cmatch '^[a-z]$')
        $uc = $cmd.ToUpper()

        switch ($uc) {
            'M' {
                $x = [double]$toks[$i]; $y = [double]$toks[$i + 1]; $i += 2
                if ($rel) { $x += $cx; $y += $cy }
                $cur = @{ closed = $false; pts = (New-Object System.Collections.Generic.List[double]) }; $subs.Add($cur)
                $cx = $x; $cy = $y; $sx = $x; $sy = $y; $cur.pts.Add($cx); $cur.pts.Add($cy)
            }
            'L' {
                $x = [double]$toks[$i]; $y = [double]$toks[$i + 1]; $i += 2
                if ($rel) { $x += $cx; $y += $cy }
                $cx = $x; $cy = $y; $cur.pts.Add($cx); $cur.pts.Add($cy)
            }
            'H' {
                $x = [double]$toks[$i]; $i += 1
                if ($rel) { $x += $cx }
                $cx = $x; $cur.pts.Add($cx); $cur.pts.Add($cy)
            }
            'V' {
                $y = [double]$toks[$i]; $i += 1
                if ($rel) { $y += $cy }
                $cy = $y; $cur.pts.Add($cx); $cur.pts.Add($cy)
            }
            'Q' {
                $qx = [double]$toks[$i]; $qy = [double]$toks[$i + 1]; $ex = [double]$toks[$i + 2]; $ey = [double]$toks[$i + 3]; $i += 4
                if ($rel) { $qx += $cx; $qy += $cy; $ex += $cx; $ey += $cy }
                for ($k = 1; $k -le $QSEG; $k++) {
                    $tt = $k / [double]$QSEG; $mt = 1.0 - $tt
                    $cur.pts.Add($mt * $mt * $cx + 2 * $mt * $tt * $qx + $tt * $tt * $ex)
                    $cur.pts.Add($mt * $mt * $cy + 2 * $mt * $tt * $qy + $tt * $tt * $ey)
                }
                $pcx = $qx; $pcy = $qy; $cx = $ex; $cy = $ey
            }
            'T' {
                $ex = [double]$toks[$i]; $ey = [double]$toks[$i + 1]; $i += 2
                if ($rel) { $ex += $cx; $ey += $cy }
                if ($lastCmd -cmatch '^[QqTt]$') { $qx = 2 * $cx - $pcx; $qy = 2 * $cy - $pcy } else { $qx = $cx; $qy = $cy }
                for ($k = 1; $k -le $QSEG; $k++) {
                    $tt = $k / [double]$QSEG; $mt = 1.0 - $tt
                    $cur.pts.Add($mt * $mt * $cx + 2 * $mt * $tt * $qx + $tt * $tt * $ex)
                    $cur.pts.Add($mt * $mt * $cy + 2 * $mt * $tt * $qy + $tt * $tt * $ey)
                }
                $pcx = $qx; $pcy = $qy; $cx = $ex; $cy = $ey
            }
            'C' {
                $c1x = [double]$toks[$i]; $c1y = [double]$toks[$i + 1]; $c2x = [double]$toks[$i + 2]; $c2y = [double]$toks[$i + 3]; $ex = [double]$toks[$i + 4]; $ey = [double]$toks[$i + 5]; $i += 6
                if ($rel) { $c1x += $cx; $c1y += $cy; $c2x += $cx; $c2y += $cy; $ex += $cx; $ey += $cy }
                for ($k = 1; $k -le $CSEG; $k++) {
                    $tt = $k / [double]$CSEG; $mt = 1.0 - $tt
                    $cur.pts.Add($mt * $mt * $mt * $cx + 3 * $mt * $mt * $tt * $c1x + 3 * $mt * $tt * $tt * $c2x + $tt * $tt * $tt * $ex)
                    $cur.pts.Add($mt * $mt * $mt * $cy + 3 * $mt * $mt * $tt * $c1y + 3 * $mt * $tt * $tt * $c2y + $tt * $tt * $tt * $ey)
                }
                $pcx = $c2x; $pcy = $c2y; $cx = $ex; $cy = $ey
            }
            'S' {
                $c2x = [double]$toks[$i]; $c2y = [double]$toks[$i + 1]; $ex = [double]$toks[$i + 2]; $ey = [double]$toks[$i + 3]; $i += 4
                if ($rel) { $c2x += $cx; $c2y += $cy; $ex += $cx; $ey += $cy }
                if ($lastCmd -cmatch '^[CcSs]$') { $c1x = 2 * $cx - $pcx; $c1y = 2 * $cy - $pcy } else { $c1x = $cx; $c1y = $cy }
                for ($k = 1; $k -le $CSEG; $k++) {
                    $tt = $k / [double]$CSEG; $mt = 1.0 - $tt
                    $cur.pts.Add($mt * $mt * $mt * $cx + 3 * $mt * $mt * $tt * $c1x + 3 * $mt * $tt * $tt * $c2x + $tt * $tt * $tt * $ex)
                    $cur.pts.Add($mt * $mt * $mt * $cy + 3 * $mt * $mt * $tt * $c1y + 3 * $mt * $tt * $tt * $c2y + $tt * $tt * $tt * $ey)
                }
                $pcx = $c2x; $pcy = $c2y; $cx = $ex; $cy = $ey
            }
            'A' {
                $rx = [double]$toks[$i]; $ry = [double]$toks[$i + 1]; $phi = [double]$toks[$i + 2]; $fa = [int][double]$toks[$i + 3]; $fs = [int][double]$toks[$i + 4]; $ex = [double]$toks[$i + 5]; $ey = [double]$toks[$i + 6]; $i += 7
                if ($rel) { $ex += $cx; $ey += $cy }
                $apts = Arc-Points $cx $cy $rx $ry $phi $fa $fs $ex $ey
                foreach ($p in $apts) { $cur.pts.Add([double]$p[0]); $cur.pts.Add([double]$p[1]) }
                $cx = $ex; $cy = $ey
            }
            'Z' {
                if ($cur) { $cur.closed = $true }
                $cx = $sx; $cy = $sy
            }
        }
        $lastCmd = $cmd
    }
    return $subs
}

function Arc-Points([double]$x0, [double]$y0, [double]$rx, [double]$ry, [double]$phiDeg, [int]$fa, [int]$fs, [double]$x1, [double]$y1) {
    $out = New-Object System.Collections.Generic.List[object]
    if ($rx -eq 0 -or $ry -eq 0) { $out.Add(@($x1, $y1)); return $out }
    $rx = [math]::Abs($rx); $ry = [math]::Abs($ry)
    $phi = $phiDeg * [math]::PI / 180.0
    $cp = [math]::Cos($phi); $sp = [math]::Sin($phi)
    $dx = ($x0 - $x1) / 2.0; $dy = ($y0 - $y1) / 2.0
    $x1p = $cp * $dx + $sp * $dy
    $y1p = -$sp * $dx + $cp * $dy
    $lam = ($x1p * $x1p) / ($rx * $rx) + ($y1p * $y1p) / ($ry * $ry)
    if ($lam -gt 1.0) { $sq = [math]::Sqrt($lam); $rx *= $sq; $ry *= $sq }
    $num = ($rx * $rx) * ($ry * $ry) - ($rx * $rx) * ($y1p * $y1p) - ($ry * $ry) * ($x1p * $x1p)
    $den = ($rx * $rx) * ($y1p * $y1p) + ($ry * $ry) * ($x1p * $x1p)
    $co = 0.0
    if ($den -gt 0) { $co = [math]::Sqrt([math]::Max(0.0, $num / $den)) }
    if ($fa -eq $fs) { $co = -$co }
    $cxp = $co * $rx * $y1p / $ry
    $cyp = -$co * $ry * $x1p / $rx
    $cx = $cp * $cxp - $sp * $cyp + ($x0 + $x1) / 2.0
    $cy = $sp * $cxp + $cp * $cyp + ($y0 + $y1) / 2.0
    $ux = ($x1p - $cxp) / $rx; $uy = ($y1p - $cyp) / $ry
    $vx = (-$x1p - $cxp) / $rx; $vy = (-$y1p - $cyp) / $ry
    $theta1 = Angle2 1.0 0.0 $ux $uy
    $dtheta = Angle2 $ux $uy $vx $vy
    if ($fs -eq 0 -and $dtheta -gt 0) { $dtheta -= 2 * [math]::PI }
    if ($fs -eq 1 -and $dtheta -lt 0) { $dtheta += 2 * [math]::PI }
    $steps = [int][math]::Max(2, [math]::Ceiling([math]::Abs($dtheta) / ($ARCSTEP * [math]::PI / 180.0)))
    for ($k = 1; $k -le $steps; $k++) {
        $th = $theta1 + $dtheta * $k / $steps
        $ct = [math]::Cos($th); $st = [math]::Sin($th)
        $px = $cx + $rx * $ct * $cp - $ry * $st * $sp
        $py = $cy + $rx * $ct * $sp + $ry * $st * $cp
        $out.Add(@($px, $py))
    }
    return $out
}

function Angle2([double]$ux, [double]$uy, [double]$vx, [double]$vy) {
    $dot = $ux * $vx + $uy * $vy
    $len = [math]::Sqrt(($ux * $ux + $uy * $uy) * ($vx * $vx + $vy * $vy))
    if ($len -eq 0) { return 0.0 }
    $c = $dot / $len
    if ($c -gt 1.0) { $c = 1.0 } elseif ($c -lt -1.0) { $c = -1.0 }
    $a = [math]::Acos($c)
    if (($ux * $vy - $uy * $vx) -lt 0) { $a = -$a }
    return $a
}

# Flatten a list of (x,y) doubles (already xform-applied) to "v0,v1,..." of fixed ints.
function Flat([System.Collections.Generic.List[double]]$pts, $xf) {
    $sb = New-Object Text.StringBuilder
    for ($j = 0; $j -lt $pts.Count; $j += 2) {
        if ($j -gt 0) { [void]$sb.Append(',') }
        [void]$sb.Append((U (Apply-X $xf $pts[$j])))
        [void]$sb.Append(',')
        [void]$sb.Append((U (Apply-Y $xf $pts[$j + 1])))
    }
    return $sb.ToString()
}

# Ellipse (cx,cy,rx,ry) optionally rotated by rotDeg about (rcx,rcy) -> flat polygon of fixed ints.
function Ellipse-Flat([double]$ecx, [double]$ecy, [double]$erx, [double]$ery, [double]$rotDeg, [double]$rcx, [double]$rcy, $xf) {
    $ang = $rotDeg * [math]::PI / 180.0
    $ca = [math]::Cos($ang); $sa = [math]::Sin($ang)
    $sb = New-Object Text.StringBuilder
    for ($k = 0; $k -lt $ELLSEG; $k++) {
        $th = 2.0 * [math]::PI * $k / $ELLSEG
        $px = $ecx + $erx * [math]::Cos($th)
        $py = $ecy + $ery * [math]::Sin($th)
        if ($rotDeg -ne 0) {
            $ox = $px - $rcx; $oy = $py - $rcy
            $px = $rcx + $ox * $ca - $oy * $sa
            $py = $rcy + $ox * $sa + $oy * $ca
        }
        if ($k -gt 0) { [void]$sb.Append(',') }
        [void]$sb.Append((U (Apply-X $xf $px))); [void]$sb.Append(','); [void]$sb.Append((U (Apply-Y $xf $py)))
    }
    return $sb.ToString()
}

# Split an SVG body into drawable element tags (circle/ellipse/rect/path), in order.
function Get-Elements([string]$svg) {
    $out = New-Object System.Collections.Generic.List[string]
    foreach ($m in [regex]::Matches($svg, '<(path|circle|ellipse|rect)\b[^>]*>')) { $out.Add($m.Value) }
    return $out
}

# --------------------------------------------------------------- emitters ---
# Emit the body (list of helper call lines) for one asset. $mono: icons (stroke, currentColor).
function Emit-Asset([string]$svg, [int]$vb, [bool]$mono, [ref]$failRef) {
    $lines = New-Object System.Collections.Generic.List[string]
    $xf = New-Xform
    $gm = [regex]::Match($svg, '<g\b[^>]*transform="([^"]*)"')
    if ($gm.Success) { $xf = Parse-GroupXform $gm.Groups[1].Value }
    $swDefault = [double](Attr ([regex]::Match($svg, '<svg\b[^>]*>').Value) 'stroke-width')
    if ($swDefault -le 0) { $swDefault = 2.0 }

    foreach ($tag in (Get-Elements $svg)) {
        $kind = [regex]::Match($tag, '^<(\w+)').Groups[1].Value
        $fill = Attr $tag 'fill'
        $stroke = Attr $tag 'stroke'
        $swAttr = Attr $tag 'stroke-width'
        $sw = $swDefault
        if ($swAttr -ne '') { $sw = [double]$swAttr }
        $swFixed = U ($sw * $xf.s)

        if ($mono) {
            # icons: every shape is a currentColor stroke of width `sw`
            if ($kind -eq 'circle') {
                $c = [double](Attr $tag 'cx'); $cyv = [double](Attr $tag 'cy'); $r = [double](Attr $tag 'r')
                $lines.Add("    _ad_circle_stroke(pt, pix, $(U (Apply-X $xf $c)), $(U (Apply-Y $xf $cyv)), $(U ($r * $xf.s)), ox, oy, size, $vb, $swFixed, color)")
            }
            elseif ($kind -eq 'rect') {
                $x = [double](Attr $tag 'x'); $y = [double](Attr $tag 'y'); $w = [double](Attr $tag 'width'); $h = [double](Attr $tag 'height')
                $rx = Attr $tag 'rx'; $rr = 0.0; if ($rx -ne '') { $rr = [double]$rx }
                $lines.Add("    _ad_rrect_stroke(pt, pix, $(U (Apply-X $xf $x)), $(U (Apply-Y $xf $y)), $(U ($w * $xf.s)), $(U ($h * $xf.s)), $(U ($rr * $xf.s)), ox, oy, size, $vb, $swFixed, color)")
            }
            elseif ($kind -eq 'path') {
                $d = Attr $tag 'd'
                $subs = Parse-Path $d
                foreach ($s in $subs) {
                    if ($s.pts.Count -lt 2) { continue }
                    $closed = if ($s.closed) { 'True' } else { 'False' }
                    $lines.Add("    _ad_stroke(pt, pix, [$(Flat $s.pts $xf)], ox, oy, size, $vb, $swFixed, $closed, color)")
                }
            }
        }
        else {
            # emoji: per-shape colour; fill -> polygon/circle/rrect, stroke -> polyline
            $hasFill = ($fill -ne '' -and $fill -ne 'none')
            $hasStroke = ($stroke -ne '' -and $stroke -ne 'none')
            if (-not $hasFill -and -not $hasStroke) { $hasFill = $true; $fill = '#000000' }
            $fillCol = Parse-Color $fill
            $strokeCol = Parse-Color $stroke
            if ($kind -eq 'circle') {
                $c = [double](Attr $tag 'cx'); $cyv = [double](Attr $tag 'cy'); $r = [double](Attr $tag 'r')
                if ($hasFill) { $lines.Add("    _ad_circle(pt, pix, $(U (Apply-X $xf $c)), $(U (Apply-Y $xf $cyv)), $(U ($r * $xf.s)), ox, oy, size, $vb, $fillCol)") }
                if ($hasStroke) { $lines.Add("    _ad_circle_stroke(pt, pix, $(U (Apply-X $xf $c)), $(U (Apply-Y $xf $cyv)), $(U ($r * $xf.s)), ox, oy, size, $vb, $swFixed, $strokeCol)") }
            }
            elseif ($kind -eq 'ellipse') {
                $ecx = [double](Attr $tag 'cx'); $ecy = [double](Attr $tag 'cy'); $erx = [double](Attr $tag 'rx'); $ery = [double](Attr $tag 'ry')
                $rot = 0.0; $rcx = 0.0; $rcy = 0.0
                $rm = [regex]::Match((Attr $tag 'transform'), 'rotate\(\s*([-0-9.eE]+)(?:[\s,]+([-0-9.eE]+)[\s,]+([-0-9.eE]+))?\s*\)')
                if ($rm.Success) { $rot = [double]$rm.Groups[1].Value; if ($rm.Groups[2].Success) { $rcx = [double]$rm.Groups[2].Value; $rcy = [double]$rm.Groups[3].Value } }
                $flat = Ellipse-Flat $ecx $ecy $erx $ery $rot $rcx $rcy $xf
                if ($hasFill) { $lines.Add("    _ad_fill(pt, pix, [$flat], ox, oy, size, $vb, $fillCol)") }
                if ($hasStroke) { $lines.Add("    _ad_stroke(pt, pix, [$flat], ox, oy, size, $vb, $swFixed, True, $strokeCol)") }
            }
            elseif ($kind -eq 'rect') {
                $x = [double](Attr $tag 'x'); $y = [double](Attr $tag 'y'); $w = [double](Attr $tag 'width'); $h = [double](Attr $tag 'height')
                $rx = Attr $tag 'rx'; $rr = 0.0; if ($rx -ne '') { $rr = [double]$rx }
                if ($hasFill) { $lines.Add("    _ad_rrect(pt, pix, $(U (Apply-X $xf $x)), $(U (Apply-Y $xf $y)), $(U ($w * $xf.s)), $(U ($h * $xf.s)), $(U ($rr * $xf.s)), ox, oy, size, $vb, $fillCol)") }
                if ($hasStroke) { $lines.Add("    _ad_rrect_stroke(pt, pix, $(U (Apply-X $xf $x)), $(U (Apply-Y $xf $y)), $(U ($w * $xf.s)), $(U ($h * $xf.s)), $(U ($rr * $xf.s)), ox, oy, size, $vb, $swFixed, $strokeCol)") }
            }
            elseif ($kind -eq 'path') {
                $d = Attr $tag 'd'
                $subs = Parse-Path $d
                foreach ($s in $subs) {
                    if ($s.pts.Count -lt 2) { continue }
                    $flat = Flat $s.pts $xf
                    if ($hasFill) { $lines.Add("    _ad_fill(pt, pix, [$flat], ox, oy, size, $vb, $fillCol)") }
                    if ($hasStroke) {
                        $closed = if ($s.closed) { 'True' } else { 'False' }
                        $lines.Add("    _ad_stroke(pt, pix, [$flat], ox, oy, size, $vb, $swFixed, $closed, $strokeCol)")
                    }
                }
            }
        }
    }
    if ($lines.Count -eq 0) { $failRef.Value = 'no drawable shapes' }
    return $lines
}

function Build-File([string]$dir, [bool]$mono, [int]$vb, [string[]]$order, [string]$fnPrefix, [string]$dispatch, [string]$namesFn, [string]$outPath, [string]$extraParam) {
    $sb = New-Object Text.StringBuilder
    [void]$sb.AppendLine('# GENERATED by tools/svg_to_tigr.ps1 - do not edit by hand.')
    [void]$sb.AppendLine('# One draw function per asset + a name->drawer dispatch.')
    [void]$sb.AppendLine('')
    if ($mono) {
        [void]$sb.AppendLine('from assets_daomai._render import _ad_stroke, _ad_circle_stroke, _ad_rrect_stroke')
    }
    else {
        [void]$sb.AppendLine('from assets_daomai._render import _ad_stroke, _ad_fill, _ad_circle, _ad_circle_stroke, _ad_rrect, _ad_rrect_stroke')
    }
    [void]$sb.AppendLine('')
    $ok = 0; $fails = New-Object System.Collections.Generic.List[string]
    $names = New-Object System.Collections.Generic.List[string]
    foreach ($name in $order) {
        $file = Join-Path $dir ($name + '.svg')
        if (-not (Test-Path $file)) { $fails.Add("${name}: file missing"); continue }
        $svg = [IO.File]::ReadAllText($file)
        $fail = ''
        $lines = Emit-Asset $svg $vb $mono ([ref]$fail)
        if ($fail -ne '') { $fails.Add("${name}: $fail"); continue }
        $fn = $fnPrefix + (Ident $name)
        [void]$sb.AppendLine("def ${fn}(pt, pix, ox, oy, size$extraParam):")
        foreach ($ln in $lines) { [void]$sb.AppendLine($ln) }
        [void]$sb.AppendLine('')
        $names.Add($name)
        $ok++
    }
    # dispatch
    [void]$sb.AppendLine("def ${dispatch}(pt, pix, name, ox, oy, size$extraParam) -> bool:")
    $first = $true
    foreach ($name in $names) {
        $fn = $fnPrefix + (Ident $name)
        $kw = if ($first) { 'if' } else { 'elif' }; $first = $false
        $argTail = if ($extraParam -ne '') { ', color' } else { '' }
        [void]$sb.AppendLine("    $kw name == `"$name`":")
        [void]$sb.AppendLine("        ${fn}(pt, pix, ox, oy, size$argTail)")
        [void]$sb.AppendLine("        return True")
    }
    [void]$sb.AppendLine('    return False')
    [void]$sb.AppendLine('')
    # names list
    [void]$sb.AppendLine("def ${namesFn}() -> list[str]:")
    $quoted = ($names | ForEach-Object { "`"$_`"" }) -join ', '
    [void]$sb.AppendLine("    out: list[str] = [$quoted]")
    [void]$sb.AppendLine('    return out')
    [IO.File]::WriteAllText($outPath, ($sb.ToString() -replace "`r`n", "`n"), $Utf8)
    return @{ ok = $ok; fails = $fails; names = $names }
}

# --------------------------------------------------------------- run it ---
$iconOrder = @(Get-ChildItem $IconDir -Filter *.svg | Sort-Object Name | ForEach-Object { $_.BaseName })
$emojiOrder = @()
$manifest = Join-Path $EmojiDir 'manifest.json'
if (Test-Path $manifest) { $emojiOrder = @((Get-Content $manifest -Raw | ConvertFrom-Json).icons | ForEach-Object { $_.name }) }
else { $emojiOrder = @(Get-ChildItem $EmojiDir -Filter *.svg | Sort-Object Name | ForEach-Object { $_.BaseName }) }

$r1 = Build-File $IconDir $true 24 $iconOrder '_ic_' '_icon_paint' '_icon_names' (Join-Path $Sub '_icons.tg') ', color'
$r2 = Build-File $EmojiDir $false 128 $emojiOrder '_em_' '_emoji_paint' '_emoji_names' (Join-Path $Sub '_emoji.tg') ''

Write-Output "icons:  $($r1.ok) ok / $($iconOrder.Count) total"
foreach ($f in $r1.fails) { Write-Output "  ICON FAIL $f" }
Write-Output "emoji:  $($r2.ok) ok / $($emojiOrder.Count) total"
foreach ($f in $r2.fails) { Write-Output "  EMOJI FAIL $f" }
