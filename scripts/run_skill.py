#!/usr/bin/env python3
"""Python runner and input validator for fnt-vietnamese-fulltext-search-accent."""

import argparse
import json
import sys
from pathlib import Path
from typing import Any, Dict, List

SKILL_SPEC: Dict[str, Any] = json.loads(r"""{
  "id": "414",
  "slug": "fnt-vietnamese-fulltext-search-accent",
  "title": "Tối ưu tìm kiếm tiếng Việt không dấu/có dấu (Postgres unaccent / Meilisearch)",
  "description": "Thiết kế và tối ưu hệ thống tìm kiếm tiếng Việt thông minh hỗ trợ gõ không dấu tìm ra có dấu, xử lý chữ đ/Đ, lỗi gõ Telex/VNI và typo trên PostgreSQL (unaccent + pg_trgm) hoặc Meilisearch / Typesense.",
  "category": "Tích hợp Web/App & Fintech Việt Nam",
  "language": "vi",
  "nd30Compliant": false,
  "inputsRequired": [
    {
      "field": "Kiến trúc lưu trữ & quy mô dữ liệu",
      "detail": "Số lượng bản ghi cần tìm (dưới 500k dùng Postgres là đủ, trên 1M hoặc cần faceted search phức tạp nên dùng Meilisearch/Typesense)."
    },
    {
      "field": "Các trường dữ liệu cần tìm kiếm",
      "detail": "Tên sản phẩm, SKU, mô tả, tên khách hàng, số điện thoại hoặc tên địa phương."
    },
    {
      "field": "Từ điển đồng nghĩa (Synonyms)",
      "detail": "Các cặp từ viết tắt phổ biến tiếng Việt (ví dụ: 'HCM' <-> 'Ho Chi Minh', 'HN' <-> 'Ha Noi', 'dt' <-> 'dien thoai')."
    },
    {
      "field": "Yêu cầu tốc độ phản hồi (SLA)",
      "detail": "Thời gian trả kết quả Autocomplete thường yêu cầu < 50ms - 100ms."
    }
  ],
  "workflowSteps": [
    {
      "stepTitle": "Xây dựng hàm chuẩn hóa tiếng Việt (Unicode + đ/Đ)",
      "actions": [
        "Viết hàm normalizeVietnamese(text): chuyển về chữ thường (toLowerCase), chuẩn hóa NFD, xóa toàn bộ dấu tổ hợp [\\u0300-\\u036f], và thay thế riêng đ/Đ thành d.",
        "Trong PostgreSQL, tạo hàm immutable wrapper `immutable_unaccent(text)` (vì hàm `unaccent` mặc định là STABLE nên không dùng trực tiếp trong Index được)."
      ]
    },
    {
      "stepTitle": "Thiết lập Index tìm kiếm hiệu năng cao trên PostgreSQL",
      "actions": [
        "Thêm cột `search_text` (hoặc Generated Column) chứa nội dung đã bỏ dấu và chuẩn hóa từ các trường quan trọng.",
        "Bật extension `pg_trgm` và tạo GIN Index (`CREATE INDEX idx_search_trgm ON products USING GIN (search_text gin_trgm_ops)`) để truy vấn ILIKE '%tu khoa%' hoặc similarity() đạt tốc độ mili-giây."
      ]
    },
    {
      "stepTitle": "Cấu hình Search Engine (Meilisearch / Typesense) nếu cần nâng cao",
      "actions": [
        "Đưa cả trường có dấu và trường đã chạy `normalizeVietnamese` vào searchableAttributes (hoặc cấu hình custom normalization map chữ đ -> d).",
        "Thiết lập rankingRules (exactness, proximity, typo, attribute) và bộ synonyms tiếng Việt phổ biến."
      ]
    },
    {
      "stepTitle": "Xử lý ưu tiên kết quả khớp chính xác và gõ dấu đúng",
      "actions": [
        "Khi xếp hạng kết quả, cộng điểm ưu tiên (boost) nếu truy vấn gốc có dấu khớp chính xác với tên gốc có dấu (ví dụ gõ 'cá' ưu tiên 'Cá' hơn 'Cà').",
        "Áp dụng cơ chế fallback: tìm kiếm chính xác/prefix trước, nếu ít kết quả mới nới lỏng sang fuzzy trigram."
      ]
    },
    {
      "stepTitle": "Đồng bộ dữ liệu tìm kiếm và đo lường chất lượng",
      "actions": [
        "Nếu dùng Meilisearch/Typesense, đồng bộ thay đổi từ DB qua hàng đợi bất đồng bộ (outbox/worker) theo batch để không làm chậm API ghi.",
        "Theo dõi các từ khóa tìm kiếm trả về 0 kết quả (zero-result queries) hàng tuần để bổ sung từ đồng nghĩa hoặc sửa dữ liệu."
      ]
    }
  ],
  "rules": [
    "Hàm chuẩn hóa JS/TS chuẩn: str.normalize('NFD').replace(/[\\u0300-\\u036f]/g, '').replace(/[đĐ]/g, 'd').toLowerCase().trim().",
    "Trong PostgreSQL, luôn bọc unaccent bằng hàm IMMUTABLE khi tạo Functional Index hoặc Generated Column.",
    "Ngưỡng similarity pg_trgm mặc định 0.3; với từ khóa ngắn tiếng Việt (2-3 ký tự), nên chuyển sang prefix match (LIKE 'tu%') thay vì trigram."
  ],
  "pitfalls": [
    "Chỉ dùng `.normalize('NFD').replace(/[\\u0300-\\u036f]/g, '')` mà quên xử lý chữ 'đ'/'Đ', khiến tìm 'duong' không ra 'đường'.",
    "Chạy `WHERE unaccent(name) ILIKE '%...%'` trực tiếp trên cột gốc không có GIN Index gây Full Table Scan làm treo database khi bảng lớn.",
    "Không hỗ trợ tìm theo mã SKU/SĐT chính xác dẫn đến gõ mã sản phẩm lại bị fuzzy match ra các sản phẩm khác."
  ],
  "checklist": [
    "Hàm normalizeVietnamese chuẩn xác cho cả Node.js/TypeScript và PostgreSQL (IMMUTABLE).",
    "Migration tạo Generated Column + GIN `gin_trgm_ops` index (hoặc cấu hình index Meilisearch).",
    "Bộ test case kiểm tra: có dấu, không dấu, chữ đ/Đ, sai chính tả nhẹ và từ đồng nghĩa.",
    "Báo cáo benchmark thời gian truy vấn < 50ms trên tập dữ liệu mẫu."
  ]
}""")


def build_template() -> Dict[str, str]:
    """Create starter JSON keyed by every required field."""
    return {item["field"]: "" for item in SKILL_SPEC["inputsRequired"]}


def validate_payload(payload: Dict[str, Any]) -> Dict[str, Any]:
    """Validate input JSON against required fields."""
    missing: List[str] = []
    present: List[str] = []
    for item in SKILL_SPEC["inputsRequired"]:
        field = item["field"]
        val = payload.get(field)
        if val is None or (isinstance(val, str) and not val.strip()):
            missing.append(field)
        else:
            present.append(field)
    total = len(SKILL_SPEC["inputsRequired"])
    score = round((len(present) / total) * 100, 1) if total else 100.0
    return {
        "skill": SKILL_SPEC["slug"],
        "ready": len(missing) == 0,
        "readinessPercent": score,
        "presentFields": present,
        "missingFields": missing,
    }


def render_runbook(payload: Dict[str, Any]) -> str:
    """Render structured Markdown runbook from supplied inputs."""
    lines = [
        f"# Runbook: [{SKILL_SPEC['id']}] {SKILL_SPEC['title']}",
        f"- Category: {SKILL_SPEC['category']}",
        "",
        "## Provided Inputs",
    ]
    for item in SKILL_SPEC["inputsRequired"]:
        field = item["field"]
        lines.append(f"- **{field}**: {payload.get(field, '<missing>')}")
    lines.append("")
    lines.append("## Workflow Steps")
    for idx, step in enumerate(SKILL_SPEC["workflowSteps"], start=1):
        lines.append(f"{idx}. **{step['stepTitle']}**")
        for act in step["actions"]:
            lines.append(f"   - {act}")
    lines.append("")
    lines.append("## Checklist")
    for chk in SKILL_SPEC["checklist"]:
        lines.append(f"- [ ] {chk}")
    return "\n".join(lines)


def main() -> int:
    parser = argparse.ArgumentParser(description=f"Runner for {SKILL_SPEC['slug']}")
    parser.add_argument("--info", action="store_true")
    parser.add_argument("--checklist", action="store_true")
    parser.add_argument("--template", metavar="FILE")
    parser.add_argument("--validate", metavar="FILE")
    parser.add_argument("--runbook", metavar="FILE")
    args = parser.parse_args()

    if args.template:
        out_path = Path(args.template)
        out_path.write_text(json.dumps(build_template(), indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
        print(f"Wrote starter input template to {out_path}")
        return 0
    if args.validate:
        data = json.loads(Path(args.validate).read_text(encoding="utf-8"))
        report = validate_payload(data)
        print(json.dumps(report, indent=2, ensure_ascii=False))
        return 0 if report["ready"] else 2
    if args.runbook:
        data = json.loads(Path(args.runbook).read_text(encoding="utf-8"))
        print(render_runbook(data))
        return 0
    if args.checklist:
        for idx, chk in enumerate(SKILL_SPEC["checklist"], start=1):
            print(f"{idx}. [ ] {chk}")
        return 0

    print(json.dumps({
        "id": SKILL_SPEC["id"],
        "slug": SKILL_SPEC["slug"],
        "title": SKILL_SPEC["title"],
        "category": SKILL_SPEC["category"],
        "requiredInputCount": len(SKILL_SPEC["inputsRequired"]),
        "workflowStepCount": len(SKILL_SPEC["workflowSteps"]),
    }, indent=2, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    sys.exit(main())
