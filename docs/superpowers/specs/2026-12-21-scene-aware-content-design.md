# Từ vựng, cụm từ và đoạn văn bám theo ngữ cảnh bức hình

Ngày: 2026-12-21. Quy mô: thay đổi nhỏ (phần lớn ở `server/src`).

## Ý định
Người học chụp một góc quen thuộc. Từ, cụm và đoạn văn phải thuộc về **cảnh đó**
(bàn làm việc thì "type on the keyboard", "take a break"; quán cà phê thì
"order a latte"), không phải cụm chung chung cho từng đồ vật. Bài mẫu hiện tại
(laptop, glasses, shirt, phone, keyboard) có cụm lạc cảnh như "on the laptop",
"in a black shirt", "check the phone" (nghĩa Việt "kiểm tra điện thoại" không tự nhiên).

## Mục tiêu
- Model xác định cảnh trước, rồi chọn nghĩa, cụm và đoạn văn theo cảnh.
- Cụm bám **điều người ta thường làm trong cảnh đó** (đã chốt), nhưng chỉ với đồ vật
  **có thật trong ảnh**. Không tả sự kiện như đang diễn ra trong ảnh.
- Nghĩa tiếng Việt tự nhiên, hợp cảnh ("xem điện thoại", "áo sơ mi" hay "áo thun" theo ảnh).
- Cụm vi phạm luật hiện có (bare-place, adj+noun) không lọt qua nữa.
- Trả thêm `scene` để sau này làm tên bài học.

## Không làm (non-goals)
- Không thêm lượt gọi model (không hai bước, không chấm lại bằng model).
- Không đổi app Flutter trong lần này. App chưa dùng `scene`; đặt tên bài là việc sau.
- Không đổi luồng audio, hạn mức, xác thực.

## Anti-goals
- Cảnh hóa quá đà: cụm nói về thứ không có trong ảnh, hoặc đoán nghề nghiệp, ý định.
- Chậm hơn hoặc tốn hạn mức hơn (hiện khoảng 17 giây một bài).

## Các hướng đã cân nhắc
- **A. Sửa prompt + trường `scene`, một lượt gọi (đã chọn).**
- B. Hai bước (mô tả cảnh rồi viết bài): bám cảnh hơn nhưng thêm một lượt gọi, chậm và tốn Gemini free tier.
- C. A cộng model chấm lại: chậm và tốn nhất; chỉ thêm nếu A chưa đạt.

## Thiết kế
1. **Schema** (`schema.ts`): `ModelLessonSchema` thêm `scene: { english, vietnamese }`
   (cụm danh từ ngắn, ví dụ "a home workspace" / "Góc làm việc tại nhà"). Phía response,
   `LessonContent` thêm `scene` **tùy chọn**, nên app cũ và bài cũ trong database không hỏng.
2. **Prompt** (`prompts.ts`, `lessonSystemPrompt`):
   - Bước đầu: gọi tên cảnh (`scene`) từ toàn bộ ảnh.
   - Chọn nghĩa Việt theo cảnh. Phrases: "cụm người ta thường nói và làm trong cảnh này với đồ vật đó".
     Bỏ câu "may describe a way to use the object" cho thành "chọn theo cảnh".
   - Đoạn văn kể một tình huống thật của cảnh, không thêm suy đoán (công việc, ý định).
   - Thêm yêu cầu nghĩa Việt tự nhiên (ví dụ "xem điện thoại", không "kiểm tra điện thoại" khi nghĩa là nhìn vào).
   - Cập nhật `EXAMPLE_LESSON` có `scene`, và thêm lời nhắc "ví dụ chỉ là hình dạng JSON".
3. **Đoạn văn riêng** (`PARAGRAPH_SYSTEM_PROMPT`, `/paragraph`): nhận `scene` tùy chọn
   trong request để giữ đúng cảnh; không có thì chạy như cũ.
4. **Validator** (`validate.ts`): `scene` thiếu hoặc rỗng thì lấy chuỗi rỗng, không bắt repair.
   Soi lại vì sao "on the laptop" và "in a black shirt" qua được `phraseIssues`
   (regex `BARE_PLACE`, `PLACES`, `FIXED_PLACE`) và chặn cho đúng.
5. **Test**: cập nhật test hiện có theo schema mới, thêm test cho `scene`
   (có, thiếu, rỗng) và cho hai cụm trên bị bắt.

## Cách kiểm chứng
- 115 test server qua, `npx tsc --noEmit` sạch.
- Chạy server thật với 3 đến 4 ảnh của bạn (server không lưu ảnh nên cần bạn đưa) và so
  trước/sau về cụm và đoạn văn. **Chưa kiểm chứng được nếu không có ảnh.**

## Để người làm quyết
- Cách diễn đạt chính xác của prompt, độ dài `scene`.
- Cách sửa validator, miễn không làm tăng tỉ lệ repair đáng kể.
