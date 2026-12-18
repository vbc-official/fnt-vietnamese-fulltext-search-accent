#!/usr/bin/env node
"use strict";

const fs = require("fs");
const path = require("path");

const SKILL_SPEC = {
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
};

function buildTemplate() {
  const tpl = {};
  for (const item of SKILL_SPEC.inputsRequired) {
    tpl[item.field] = "";
  }
  return tpl;
}

function validateInput(payload) {
  const present = [];
  const missing = [];
  for (const item of SKILL_SPEC.inputsRequired) {
    const val = payload[item.field];
    if (val === undefined || val === null || String(val).trim() === "") missing.push(item.field);
    else present.push(item.field);
  }
  const total = SKILL_SPEC.inputsRequired.length;
  const score = total > 0 ? Math.round((present.length / total) * 1000) / 10 : 100;
  return { slug: SKILL_SPEC.slug, ready: missing.length === 0, readinessPercent: score, presentFields: present, missingFields: missing };
}

function main() {
  const args = process.argv.slice(2);
  const tplIdx = args.indexOf("--template");
  if (tplIdx !== -1 && args[tplIdx + 1]) {
    const target = path.resolve(args[tplIdx + 1]);
    fs.writeFileSync(target, JSON.stringify(buildTemplate(), null, 2) + "\n", "utf8");
    console.log("Created template:", target);
    return;
  }
  const valIdx = args.indexOf("--validate");
  if (valIdx !== -1 && args[valIdx + 1]) {
    const result = validateInput(JSON.parse(fs.readFileSync(path.resolve(args[valIdx + 1]), "utf8")));
    console.log(JSON.stringify(result, null, 2));
    if (!result.ready) process.exitCode = 2;
    return;
  }
  if (args.includes("--checklist")) {
    SKILL_SPEC.checklist.forEach((item, i) => console.log(`${i + 1}. [ ] ${item}`));
    return;
  }
  console.log(JSON.stringify({
    id: SKILL_SPEC.id,
    slug: SKILL_SPEC.slug,
    title: SKILL_SPEC.title,
    category: SKILL_SPEC.category,
    requiredFields: SKILL_SPEC.inputsRequired.map((x) => x.field),
  }, null, 2));
}

if (require.main === module) {
  main();
}

module.exports = { SKILL_SPEC, buildTemplate, validateInput };
