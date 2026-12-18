<#
.SYNOPSIS
PowerShell runner for standalone skill repository fnt-vietnamese-fulltext-search-accent.
#>
[CmdletBinding()]
param(
    [ValidateSet('Info', 'Checklist', 'Template', 'Validate', 'InstallLocal')]
    [string]$Mode = 'Info',
    [string]$Path = '',
    [string]$TargetDir = '.agents/skills/fnt-vietnamese-fulltext-search-accent'
)

$ErrorActionPreference = 'Stop'
$SkillId = '414'
$SkillSlug = 'fnt-vietnamese-fulltext-search-accent'
$RepoUrl = 'https://github.com/vbc-official/fnt-vietnamese-fulltext-search-accent.git'

$RequiredInputs = @(
    @{ Field = 'Kiến trúc lưu trữ & quy mô dữ liệu'; Detail = 'Số lượng bản ghi cần tìm (dưới 500k dùng Postgres là đủ, trên 1M hoặc cần faceted search phức tạp nên dùng Meilisearch/Typesense).' },
    @{ Field = 'Các trường dữ liệu cần tìm kiếm'; Detail = 'Tên sản phẩm, SKU, mô tả, tên khách hàng, số điện thoại hoặc tên địa phương.' },
    @{ Field = 'Từ điển đồng nghĩa (Synonyms)'; Detail = 'Các cặp từ viết tắt phổ biến tiếng Việt (ví dụ: ''HCM'' <-> ''Ho Chi Minh'', ''HN'' <-> ''Ha Noi'', ''dt'' <-> ''dien thoai'').' },
    @{ Field = 'Yêu cầu tốc độ phản hồi (SLA)'; Detail = 'Thời gian trả kết quả Autocomplete thường yêu cầu < 50ms - 100ms.' }
)
$Checklist = @(
    'Hàm normalizeVietnamese chuẩn xác cho cả Node.js/TypeScript và PostgreSQL (IMMUTABLE).',
    'Migration tạo Generated Column + GIN `gin_trgm_ops` index (hoặc cấu hình index Meilisearch).',
    'Bộ test case kiểm tra: có dấu, không dấu, chữ đ/Đ, sai chính tả nhẹ và từ đồng nghĩa.',
    'Báo cáo benchmark thời gian truy vấn < 50ms trên tập dữ liệu mẫu.'
)

switch ($Mode) {
    'Info' {
        [PSCustomObject]@{
            Id = $SkillId
            Slug = $SkillSlug
            Title = 'Tối ưu tìm kiếm tiếng Việt không dấu/có dấu (Postgres unaccent / Meilisearch)'
            Category = 'Tích hợp Web/App & Fintech Việt Nam'
            RequiredInputs = $RequiredInputs.Count
            ChecklistItems = $Checklist.Count
            CloneCommand = "git clone $RepoUrl $TargetDir"
        } | Format-List
    }
    'Checklist' {
        for ($i = 0; $i -lt $Checklist.Count; $i++) {
            Write-Output ("{0}. [ ] {1}" -f ($i + 1), $Checklist[$i])
        }
    }
    'Template' {
        $outPath = if ($Path) { $Path } else { "$SkillSlug-input.json" }
        $tpl = [ordered]@{}
        foreach ($item in $RequiredInputs) { $tpl[$item.Field] = '' }
        $tpl | ConvertTo-Json -Depth 4 | Set-Content -Path $outPath -Encoding UTF8
        Write-Output "Created template at $outPath"
    }
    'Validate' {
        if (-not $Path -or -not (Test-Path $Path)) { throw "Provide an existing JSON file via -Path." }
        $payload = Get-Content -Path $Path -Raw -Encoding UTF8 | ConvertFrom-Json
        $missing = @()
        $present = @()
        foreach ($item in $RequiredInputs) {
            $f = $item.Field
            $val = $payload.$f
            if ($null -eq $val -or [string]::IsNullOrWhiteSpace([string]$val)) { $missing += $f } else { $present += $f }
        }
        [PSCustomObject]@{ Skill = $SkillSlug; Ready = ($missing.Count -eq 0); Present = $present; Missing = $missing } | ConvertTo-Json -Depth 4
        if ($missing.Count -gt 0) { exit 2 }
    }
    'InstallLocal' {
        git clone $RepoUrl $TargetDir
    }
}
