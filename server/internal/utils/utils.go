package utils

import (
    "errors"
    "net/url"
    "path"
    "strings"
)

var skipSchemes = map[string]bool{
    "mailto":     true,
    "tel":        true,
    "javascript": true,
    "data":       true,
}

var skipExtensions = map[string]bool{
    ".jpg": true, ".jpeg": true, ".png": true, ".gif": true, ".webp": true, ".svg": true, ".ico": true,
    ".css": true, ".js": true, ".mjs": true,
    ".pdf": true, ".zip": true, ".rar": true, ".7z": true, ".tar": true, ".gz": true, ".bz2": true, ".xz": true,
    ".mp3": true, ".mp4": true, ".avi": true, ".mov": true, ".wmv": true, ".mkv": true,
    ".woff": true, ".woff2": true, ".ttf": true, ".otf": true, ".eot": true,
}

func NormalizeURL(raw string) (string, error) {
    raw = strings.TrimSpace(raw)
    if raw == "" {
        return "", errors.New("пустой URL")
    }
    if !strings.Contains(raw, "://") {
        raw = "https://" + raw
    }
    u, err := url.Parse(raw)
    if err != nil {
        return "", err
    }
    if u.Host == "" {
        return "", errors.New("некорректный URL: нет host")
    }
    u.Fragment = ""
    return u.String(), nil
}

func DefaultPort(scheme string) string {
    if strings.EqualFold(scheme, "https") {
        return "443"
    }
    return "80"
}

func SameHost(a, b *url.URL) bool {
    if a == nil || b == nil {
        return false
    }
    ah := strings.ToLower(a.Hostname())
    bh := strings.ToLower(b.Hostname())
    if ah != bh {
        return false
    }
    ap := a.Port()
    bp := b.Port()
    if ap == "" {
        ap = DefaultPort(a.Scheme)
    }
    if bp == "" {
        bp = DefaultPort(b.Scheme)
    }
    return ap == bp
}

func StripFragment(s string) string {
    u, err := url.Parse(s)
    if err != nil {
        return s
    }
    u.Fragment = ""
    return u.String()
}

func ShouldSkipByExtension(u string) bool {
    pu, err := url.Parse(u)
    if err != nil {
        return true
    }
    ext := strings.ToLower(path.Ext(pu.Path))
    return skipExtensions[ext]
}

func IsInternalLink(base string, href string) bool {
    baseU, err := url.Parse(base)
    if err != nil {
        return false
    }
    candU, err := baseU.Parse(strings.TrimSpace(href))
    if err != nil {
        return false
    }
    if candU.Scheme != "" && skipSchemes[strings.ToLower(candU.Scheme)] {
        return false
    }
    if candU.Host == "" {
        return false
    }
    return SameHost(baseU, candU)
}

func MatchesExcludePrefixes(u string, prefixes []string) bool {
    if len(prefixes) == 0 {
        return false
    }
    pu, err := url.Parse(u)
    if err != nil {
        return false
    }
    p := pu.Path
    if p == "" {
        p = "/"
    }
    for _, pref := range prefixes {
        if pref == "" {
            continue
        }
        if !strings.HasPrefix(pref, "/") {
            pref = "/" + pref
        }
        if strings.HasPrefix(p, pref) {
            return true
        }
    }
    return false
}

func UniqPreserveOrder(items []string) []string {
    seen := make(map[string]bool, len(items))
    out := make([]string, 0, len(items))
    for _, x := range items {
        if seen[x] {
            continue
        }
        seen[x] = true
        out = append(out, x)
    }
    return out
}
