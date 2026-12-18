#!/usr/bin/env bash
set -euo pipefail

SKILL_ID="414"
SKILL_SLUG="fnt-vietnamese-fulltext-search-accent"
REPO_URL="https://github.com/vbc-official/fnt-vietnamese-fulltext-search-accent.git"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

show_help() {
  cat <<EOF
Usage: bash scripts/quickstart.sh [--info | --inputs | --checklist | --template FILE | --validate FILE | --install DIR]
Skill: [${SKILL_ID}] ${SKILL_SLUG}
EOF
}

show_info() {
  printf 'Skill ID: %s\n' "${SKILL_ID}"
  printf 'Slug:     %s\n' "${SKILL_SLUG}"
  printf 'Repo:     %s\n' "${REPO_URL}"
}

show_inputs() {
  printf 'Required inputs for %s:\n' "${SKILL_SLUG}"
  printf '  - %s: %s\n' "Kiến trúc lưu trữ & quy mô dữ liệu" "Số lượng bản ghi cần tìm (dưới 500k dùng Postgres là đủ, trên 1M hoặc cần faceted search phức tạp nên dùng Meilisearch/Typesense)."
  printf '  - %s: %s\n' "Các trường dữ liệu cần tìm kiếm" "Tên sản phẩm, SKU, mô tả, tên khách hàng, số điện thoại hoặc tên địa phương."
  printf '  - %s: %s\n' "Từ điển đồng nghĩa (Synonyms)" "Các cặp từ viết tắt phổ biến tiếng Việt (ví dụ: 'HCM' <-> 'Ho Chi Minh', 'HN' <-> 'Ha Noi', 'dt' <-> 'dien thoai')."
  printf '  - %s: %s\n' "Yêu cầu tốc độ phản hồi (SLA)" "Thời gian trả kết quả Autocomplete thường yêu cầu < 50ms - 100ms."
}

show_checklist() {
  printf 'Verification checklist for %s:\n' "${SKILL_SLUG}"
  printf '%s\n' "1. [ ] Hàm normalizeVietnamese chuẩn xác cho cả Node.js/TypeScript và PostgreSQL (IMMUTABLE)."
  printf '%s\n' "2. [ ] Migration tạo Generated Column + GIN `gin_trgm_ops` index (hoặc cấu hình index Meilisearch)."
  printf '%s\n' "3. [ ] Bộ test case kiểm tra: có dấu, không dấu, chữ đ/Đ, sai chính tả nhẹ và từ đồng nghĩa."
  printf '%s\n' "4. [ ] Báo cáo benchmark thời gian truy vấn < 50ms trên tập dữ liệu mẫu."
}

MODE="${1:---info}"
case "${MODE}" in
  --help|-h) show_help ;;
  --info) show_info ;;
  --inputs) show_inputs ;;
  --checklist) show_checklist ;;
  --playbook)
    printf 'Workflow Playbook for %s:\n' "${SKILL_SLUG}"
  printf '%s\n' "1. Xây dựng hàm chuẩn hóa tiếng Việt (Unicode + đ/Đ)"
  printf '   - %s\n' "Viết hàm normalizeVietnamese(text): chuyển về chữ thường (toLowerCase), chuẩn hóa NFD, xóa toàn bộ dấu tổ hợp [\u0300-\u036f], và thay thế riêng đ/Đ thành d."
  printf '   - %s\n' "Trong PostgreSQL, tạo hàm immutable wrapper `immutable_unaccent(text)` (vì hàm `unaccent` mặc định là STABLE nên không dùng trực tiếp trong Index được)."
  printf '%s\n' "2. Thiết lập Index tìm kiếm hiệu năng cao trên PostgreSQL"
  printf '   - %s\n' "Thêm cột `search_text` (hoặc Generated Column) chứa nội dung đã bỏ dấu và chuẩn hóa từ các trường quan trọng."
  printf '   - %s\n' "Bật extension `pg_trgm` và tạo GIN Index (`CREATE INDEX idx_search_trgm ON products USING GIN (search_text gin_trgm_ops)`) để truy vấn ILIKE '%tu khoa%' hoặc similarity() đạt tốc độ mili-giây."
  printf '%s\n' "3. Cấu hình Search Engine (Meilisearch / Typesense) nếu cần nâng cao"
  printf '   - %s\n' "Đưa cả trường có dấu và trường đã chạy `normalizeVietnamese` vào searchableAttributes (hoặc cấu hình custom normalization map chữ đ -> d)."
  printf '   - %s\n' "Thiết lập rankingRules (exactness, proximity, typo, attribute) và bộ synonyms tiếng Việt phổ biến."
  printf '%s\n' "4. Xử lý ưu tiên kết quả khớp chính xác và gõ dấu đúng"
  printf '   - %s\n' "Khi xếp hạng kết quả, cộng điểm ưu tiên (boost) nếu truy vấn gốc có dấu khớp chính xác với tên gốc có dấu (ví dụ gõ 'cá' ưu tiên 'Cá' hơn 'Cà')."
  printf '   - %s\n' "Áp dụng cơ chế fallback: tìm kiếm chính xác/prefix trước, nếu ít kết quả mới nới lỏng sang fuzzy trigram."
  printf '%s\n' "5. Đồng bộ dữ liệu tìm kiếm và đo lường chất lượng"
  printf '   - %s\n' "Nếu dùng Meilisearch/Typesense, đồng bộ thay đổi từ DB qua hàng đợi bất đồng bộ (outbox/worker) theo batch để không làm chậm API ghi."
  printf '   - %s\n' "Theo dõi các từ khóa tìm kiếm trả về 0 kết quả (zero-result queries) hàng tuần để bổ sung từ đồng nghĩa hoặc sửa dữ liệu."
    printf '\nRules & Guardrails:\n'
  printf '  * %s\n' "Hàm chuẩn hóa JS/TS chuẩn: str.normalize('NFD').replace(/[\u0300-\u036f]/g, '').replace(/[đĐ]/g, 'd').toLowerCase().trim()."
  printf '  * %s\n' "Trong PostgreSQL, luôn bọc unaccent bằng hàm IMMUTABLE khi tạo Functional Index hoặc Generated Column."
  printf '  * %s\n' "Ngưỡng similarity pg_trgm mặc định 0.3; với từ khóa ngắn tiếng Việt (2-3 ký tự), nên chuyển sang prefix match (LIKE 'tu%') thay vì trigram."
    ;;
  --template)
    OUT_FILE="${2:-input-template.json}"
    if command -v python >/dev/null 2>&1; then python "${SCRIPT_DIR}/run_skill.py" --template "${OUT_FILE}"; else node "${SCRIPT_DIR}/validate_skill.js" --template "${OUT_FILE}"; fi
    ;;
  --validate)
    IN_FILE="${2:?Missing input JSON file path}"
    if command -v python >/dev/null 2>&1; then python "${SCRIPT_DIR}/run_skill.py" --validate "${IN_FILE}"; else node "${SCRIPT_DIR}/validate_skill.js" --validate "${IN_FILE}"; fi
    ;;
  --install)
    TARGET_DIR="${2:-.agents/skills/${SKILL_SLUG}}"
    git clone "${REPO_URL}" "${TARGET_DIR}"
    ;;
  *)
    show_help
    exit 1
    ;;
esac
