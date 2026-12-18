---
name: fnt-vietnamese-fulltext-search-accent
description: >-
  Kích hoạt khi: Thanh tìm kiếm sản phẩm, khách hàng, địa chỉ hoặc tài liệu trên web/app không trả ra kết quả khi người dùng gõ không dấu (ví dụ 'ao so mi' không ra 'Áo sơ mi'). Thiết kế và tối ưu hệ thống tìm kiếm tiếng Việt thông minh hỗ trợ gõ không dấu tìm ra có dấu, xử lý chữ đ/Đ, lỗi gõ Telex/VNI và typo trên PostgreSQL (unaccent + pg_trgm) hoặc Meilisearch / Typesense. Đầu ra: Hàm normalizeVietnamese chuẩn xác cho cả Node.js/TypeScript và PostgreSQL (IMMUTABLE).
---

# Tối ưu tìm kiếm tiếng Việt không dấu/có dấu (Postgres unaccent / Meilisearch)

> **Nhóm chuyên môn:** Tích hợp Web/App & Fintech Việt Nam | **Repository:** `vbc-official/fnt-vietnamese-fulltext-search-accent`

## 1. Khi nào kích hoạt
- Thanh tìm kiếm sản phẩm, khách hàng, địa chỉ hoặc tài liệu trên web/app không trả ra kết quả khi người dùng gõ không dấu (ví dụ 'ao so mi' không ra 'Áo sơ mi').
- Cần nâng cấp khả năng tìm kiếm mờ (fuzzy search), chịu lỗi chính tả nhẹ và xếp hạng kết quả liên quan trong PostgreSQL hoặc Search Engine chuyên dụng.
- Cần xử lý triệt để đặc thù chữ 'đ'/'Đ' trong tiếng Việt (vốn không tự động chuyển về 'd' trong chuẩn Unicode NFD thông thường).

## 2. Căn cứ pháp lý & Chuẩn nghiệp vụ
- Chuẩn chuẩn hóa Unicode NFD/NFC và đặc thù bảng mã tiếng Việt: chữ 'đ' (U+0111) và 'Đ' (U+0110) không phải ký tự tổ hợp từ 'd' nên cần ánh xạ riêng.
- PostgreSQL Extensions: unaccent (bỏ dấu), pg_trgm (tìm kiếm trigram GIN/GiST) và Generated Columns (STORED) để đánh index không dấu.
- Cơ chế tokenization, typo tolerance và synonym dictionary của Meilisearch / Typesense.

## 3. Dữ liệu đầu vào cần thu thập
| Thông tin cần có | Mô tả & Yêu cầu cụ thể |
| :--- | :--- |
| **Kiến trúc lưu trữ & quy mô dữ liệu** | Số lượng bản ghi cần tìm (dưới 500k dùng Postgres là đủ, trên 1M hoặc cần faceted search phức tạp nên dùng Meilisearch/Typesense). |
| **Các trường dữ liệu cần tìm kiếm** | Tên sản phẩm, SKU, mô tả, tên khách hàng, số điện thoại hoặc tên địa phương. |
| **Từ điển đồng nghĩa (Synonyms)** | Các cặp từ viết tắt phổ biến tiếng Việt (ví dụ: 'HCM' <-> 'Ho Chi Minh', 'HN' <-> 'Ha Noi', 'dt' <-> 'dien thoai'). |
| **Yêu cầu tốc độ phản hồi (SLA)** | Thời gian trả kết quả Autocomplete thường yêu cầu < 50ms - 100ms. |

## 4. Quy trình thực hiện từng bước
### Bước 1: Xây dựng hàm chuẩn hóa tiếng Việt (Unicode + đ/Đ)
  - Viết hàm normalizeVietnamese(text): chuyển về chữ thường (toLowerCase), chuẩn hóa NFD, xóa toàn bộ dấu tổ hợp [\u0300-\u036f], và thay thế riêng đ/Đ thành d.
  - Trong PostgreSQL, tạo hàm immutable wrapper `immutable_unaccent(text)` (vì hàm `unaccent` mặc định là STABLE nên không dùng trực tiếp trong Index được).

### Bước 2: Thiết lập Index tìm kiếm hiệu năng cao trên PostgreSQL
  - Thêm cột `search_text` (hoặc Generated Column) chứa nội dung đã bỏ dấu và chuẩn hóa từ các trường quan trọng.
  - Bật extension `pg_trgm` và tạo GIN Index (`CREATE INDEX idx_search_trgm ON products USING GIN (search_text gin_trgm_ops)`) để truy vấn ILIKE '%tu khoa%' hoặc similarity() đạt tốc độ mili-giây.

### Bước 3: Cấu hình Search Engine (Meilisearch / Typesense) nếu cần nâng cao
  - Đưa cả trường có dấu và trường đã chạy `normalizeVietnamese` vào searchableAttributes (hoặc cấu hình custom normalization map chữ đ -> d).
  - Thiết lập rankingRules (exactness, proximity, typo, attribute) và bộ synonyms tiếng Việt phổ biến.

### Bước 4: Xử lý ưu tiên kết quả khớp chính xác và gõ dấu đúng
  - Khi xếp hạng kết quả, cộng điểm ưu tiên (boost) nếu truy vấn gốc có dấu khớp chính xác với tên gốc có dấu (ví dụ gõ 'cá' ưu tiên 'Cá' hơn 'Cà').
  - Áp dụng cơ chế fallback: tìm kiếm chính xác/prefix trước, nếu ít kết quả mới nới lỏng sang fuzzy trigram.

### Bước 5: Đồng bộ dữ liệu tìm kiếm và đo lường chất lượng
  - Nếu dùng Meilisearch/Typesense, đồng bộ thay đổi từ DB qua hàng đợi bất đồng bộ (outbox/worker) theo batch để không làm chậm API ghi.
  - Theo dõi các từ khóa tìm kiếm trả về 0 kết quả (zero-result queries) hàng tuần để bổ sung từ đồng nghĩa hoặc sửa dữ liệu.

## 5. Công thức & Quy tắc kiểm soát
- Hàm chuẩn hóa JS/TS chuẩn: str.normalize('NFD').replace(/[\u0300-\u036f]/g, '').replace(/[đĐ]/g, 'd').toLowerCase().trim().
- Trong PostgreSQL, luôn bọc unaccent bằng hàm IMMUTABLE khi tạo Functional Index hoặc Generated Column.
- Ngưỡng similarity pg_trgm mặc định 0.3; với từ khóa ngắn tiếng Việt (2-3 ký tự), nên chuyển sang prefix match (LIKE 'tu%') thay vì trigram.

## 6. Lỗi thường gặp & Checklist nghiệm thu
### Lỗi thực tế cần tránh
- [!] Chỉ dùng `.normalize('NFD').replace(/[\u0300-\u036f]/g, '')` mà quên xử lý chữ 'đ'/'Đ', khiến tìm 'duong' không ra 'đường'.
- [!] Chạy `WHERE unaccent(name) ILIKE '%...%'` trực tiếp trên cột gốc không có GIN Index gây Full Table Scan làm treo database khi bảng lớn.
- [!] Không hỗ trợ tìm theo mã SKU/SĐT chính xác dẫn đến gõ mã sản phẩm lại bị fuzzy match ra các sản phẩm khác.

### Checklist đầu ra bắt buộc
- [ ] Hàm normalizeVietnamese chuẩn xác cho cả Node.js/TypeScript và PostgreSQL (IMMUTABLE).
- [ ] Migration tạo Generated Column + GIN `gin_trgm_ops` index (hoặc cấu hình index Meilisearch).
- [ ] Bộ test case kiểm tra: có dấu, không dấu, chữ đ/Đ, sai chính tả nhẹ và từ đồng nghĩa.
- [ ] Báo cáo benchmark thời gian truy vấn < 50ms trên tập dữ liệu mẫu.
