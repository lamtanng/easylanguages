# Easy Languages — backend

Nhận ảnh từ app, nhờ model AI (qua **9Router**, endpoint tương thích OpenAI) nhận diện đồ vật, tạo từ/cụm/đoạn văn, kiểm tra kết quả rồi trả về cho app. API key của router chỉ nằm ở server; app không bao giờ giữ nó.

```
iPhone app ──HTTPS──▶ server này ──mạng nội bộ──▶ 9Router ──▶ các model
                      token · hạn mức · idempotency · kiểm tra JSON
```

## Trang test trên trình duyệt

Đặt `TEST_PAGE=true` trong `.env`, khởi động lại server rồi mở `http://localhost:8080/test`, hoặc `https://<địa-chỉ-ngrok>/test` trên điện thoại (Safari trên iPhone dùng được, không cần Sideloadly).

Trang cho phép chụp hoặc chọn ảnh, gửi tới server, xem bài với chấm và mũi tên chỉ đồ vật, thẻ từ và cụm, đoạn văn có in đậm cụm trọng tâm, nghe phát âm (giọng en-US của trình duyệt), bỏ đồ vật sai rồi tạo lại đoạn văn, và xem JSON thô. Đây là **client test riêng cho API**, không phải app Flutter: không có lưu trữ ngoài token trong `localStorage`, và quy tắc xếp nhãn được viết lại bằng JavaScript theo đúng quy tắc của app. Nó không thay cho việc thử app trên máy thật. Trang chỉ chạy script của chính nó và chỉ gọi API của server này (CSP). Chữ từ server được đưa lên trang bằng `textContent`, không bao giờ là HTML.

## Chạy thử không cần model thật

```sh
cd server
npm install
npm run fake-router            # giả lập 9Router tại http://127.0.0.1:20128/v1
cp .env.example .env           # sửa ROUTER_BASE_URL, ROUTER_API_KEY, VISION_MODEL (server tự đọc .env)
npm run dev
npm test                       # 50 test, không cần mạng
```

## Cấu hình (biến môi trường, xem `.env.example`)

| Biến | Ý nghĩa |
|---|---|
| `ROUTER_BASE_URL`, `ROUTER_API_KEY` | Endpoint (có `/v1`) và key của 9Router. **Secret**, không commit |
| `VISION_MODEL` | Tên model/combo cho bước đọc ảnh. **Chỉ gồm model vision**, nếu không router có thể xoay sang model không đọc được ảnh |
| `VISION_EXTRA_BODY` | Một đối tượng JSON gộp thêm vào yêu cầu gọi model nhìn ảnh, ví dụ `{"reasoning_effort":"low"}`. Với Gemini, mức suy nghĩ thấp nhanh hơn nhiều mà vẫn chỉ điểm đúng trong lần thử |
| `VISION_FALLBACK_MODEL` | Danh sách model (phân cách bằng dấu phẩy) thử **lần lượt**, không có `VISION_EXTRA_BODY`, khi model chính lỗi HTTP, ví dụ hết hạn mức 429. Hạn mức nhà cung cấp tính riêng từng model nên chuỗi nhiều model khác nhau giúp bài vẫn tạo được. Sau lỗi, model chính bị bỏ qua theo thời gian nhà cung cấp báo ("reset after 2m 8s" hoặc `Retry-After`), tối thiểu 15 giây, tối đa 5 phút. Mỗi lần gọi dự phòng tính vào `DAILY_GLOBAL_LIMIT`. Không dự phòng khi timeout |
| `TEST_PAGE` | `true` để phục vụ trang test trên trình duyệt ở `/test` (mặc định tắt). Xem mục "Trang test trên trình duyệt" |
| `TTS_ENABLED` | `true` để server tự đọc bài bằng **Kokoro-82M** (CPU, không cần GPU, giấy phép Apache 2.0). Mặc định tắt. Xem mục "Giọng đọc" |
| `TTS_VOICE` | Giọng Kokoro, mặc định `af_heart` (nữ, en-US). Ví dụ giọng nam: `am_michael`. Đổi giọng thì audio được sinh lại vì tên file có giọng |
| `AUDIO_DIR`, `MODEL_CACHE_DIR` | Nơi lưu file audio (mặc định `./data/audio`) và model (mặc định thư mục của thư viện; trong Docker là `/data/models`) |
| `TEXT_MODEL` | Model cho "tạo lại đoạn văn" (chỉ chữ). Mặc định bằng `VISION_MODEL` |
| `LESSONS_PER_DAY` | Số bài tối đa mỗi bản cài mỗi ngày (mặc định 3) |
| `PARAGRAPHS_PER_DAY` | Số lần tạo lại đoạn văn mỗi ngày (mặc định 10) |
| `QUOTA_TIMEZONE` | Múi giờ chia ngày (mặc định `Asia/Ho_Chi_Minh`) |
| `DAILY_GLOBAL_LIMIT` | **Trần cứng** số lần gọi model mỗi ngày cho toàn hệ thống, tính cả lần sửa và lần lỗi |
| `REQUEST_TIMEOUT_MS` | Tổng thời gian cho một yêu cầu (mặc định 60000, phải nhỏ hơn thời gian chờ 75 giây của app; một lượt gọi model vision mất 8 đến 15 giây và có thể cần thêm lượt sửa) |
| `MAX_IMAGE_BYTES`, `MAX_OBJECTS` | Giới hạn ảnh (mặc định 4 MB) và số đồ vật tối đa (mặc định 8; prompt xin 5 đến 8 đồ vật, ít hơn chỉ khi ảnh thật sự có ít) |
| `LOG_VALIDATION_DETAILS` | `true` chỉ khi gỡ lỗi: ghi ra luật kiểm tra nào bị vi phạm (có id đồ vật lấy từ ảnh nên đừng bật ở production) |
| `TRUST_PROXY` | `true` chỉ khi chạy sau reverse proxy do bạn kiểm soát (dùng `X-Forwarded-For` cho giới hạn tốc độ) |

## API

Mọi endpoint `/v1/*` trả `Cache-Control: no-store`. Lỗi luôn có dạng `{"error": {"code", "message"}}`.

| Endpoint | Việc |
|---|---|
| `POST /v1/installs` | Đăng ký bản cài. Trả `installId`, `token`, `quota`. App lưu `token` trong Keychain |
| `GET /v1/quota` | `limit`, `used`, `remaining`, `resetsAt` (ISO), `timezone` |
| `POST /v1/lessons` | `multipart/form-data`: `requestId` (8–64 ký tự `A-Za-z0-9_-`), `image` (JPEG/PNG). Trả `{requestId, lesson: {scene?, objects, paragraph}, quota}`. `scene` = `{english, vietnamese}`, cảnh của ảnh (tùy chọn; có thể dùng làm tên bài)` |
| `POST /v1/lessons/paragraph` | JSON `{requestId, objects: [{word, focusPhrase}], scene?: {english, vietnamese}}` (1–5 vật; `scene` tùy chọn, tối đa 80 ký tự mỗi trường, để đoạn văn bám đúng cảnh). Chỉ gửi chữ, trả `{paragraph, quota}`. Không tốn lượt bài |
| `GET /v1/audio/:key` | Chỉ có khi `TTS_ENABLED=true`. Trả file MP3 mono 48 kbps (`audio/mpeg`, nhỏ hơn WAV khoảng 10 lần) của một cụm/câu, cần token. `404` nếu chưa sinh xong hoặc không có (app dùng giọng thiết bị) |
| `GET /healthz` | Kiểm tra sống |

Xác thực: `Authorization: Bearer <token>`.

Mã lỗi: `unauthorized` 401 · `invalid_request` 400 · `invalid_image` 400/413 · `quota_exceeded` 429 (kèm `error.quota.resetsAt`) · `rate_limited` 429 · `in_progress` 409 · `no_objects` 422 (ảnh không có vật rõ ràng, không tốn lượt) · `invalid_content` 422 · `provider_error` 502 · `timeout` 504 · `service_busy` 503 (chạm trần `DAILY_GLOBAL_LIMIT`).

Hình dạng `lesson` khớp mô hình `Lesson` của app (`lib/domain/lesson.dart`): vị trí đồ vật là **một điểm** `point {x, y}` chuẩn hóa 0..1 từ góc trên trái (model chỉ điểm thay vì vẽ khung, dễ hơn và ít sai hơn). Server vẫn trả thêm `box` là một hình vuông nhỏ quanh điểm, **không phải kết quả nhận diện**, để app cũ còn vẽ được. Hai đồ vật không được chỉ vào cùng một chỗ. 1–2 cụm mỗi vật, một cụm `focus`, id ổn định (slug) khớp `^[a-z0-9-]{1,64}$` để dùng cho deep link widget. File mẫu: `test/fixtures/lesson_response.json`.

## Giọng đọc (Kokoro)

Khi `TTS_ENABLED=true`, `POST /v1/lessons` và `POST /v1/lessons/paragraph` trả thêm trường `audio` ở **cấp ngoài cùng** (không nằm trong `lesson`), khóa là câu tiếng Anh:

```json
"audio": { "at my desk": { "normal": "/v1/audio/69c7…", "slow": "/v1/audio/f8f7…" } }
```

- Server xếp hàng sinh audio **ở nền**, từng việc một (Kokoro trên CPU chậm hơn thời gian thực: khoảng 3 giây cho một câu ngắn). Thứ tự: tất cả file tốc độ thường (cụm trọng tâm, câu trong đoạn văn, các cụm còn lại, từ đơn), rồi mới đến tốc độ chậm. Khi app xin một file còn đang chờ, file đó được đưa lên đầu hàng. `POST /v1/lessons` chỉ trả kết quả sau khi các cụm trọng tâm (tốc độ thường) đã xong, tối đa 25 giây, nên bấm vào cụm chính gần như luôn nghe được ngay. Một bài 3 đồ vật mất khoảng 1 đến 1,5 phút để có đủ cả hai tốc độ.
- Tên file là hash của (giọng, tốc độ, câu) nên câu đã đọc rồi không bao giờ sinh lại, kể cả giữa các bài và sau khi khởi động lại.
- `GET /v1/audio/:key` trả `404` khi file chưa có; nếu việc đang chạy thì chờ tối đa 30 giây. App nên rơi về giọng thiết bị khi gặp `404`. Hàng đợi tối đa 300 việc, quá thì bỏ qua việc mới.
- Chỉ **câu do bài học của server tạo ra** mới được sinh audio, không có endpoint nhận chữ tùy ý.
- Model (~100 MB bản q8) tải từ Hugging Face ở lần dùng đầu tiên (khoảng 40 giây) và nằm trong `MODEL_CACHE_DIR`. Cần mạng ra ngoài ở lần đó.
- File WAV 16-bit mono 24 kHz, khoảng 30 KB mỗi giây tiếng. Chưa nén (mp3/opus cần thêm bộ mã hóa).

## Hành vi cần biết

- **Idempotency:** gọi lại cùng `requestId` trả đúng kết quả cũ (giữ 24 giờ), không gọi model và không tốn lượt. Gửi trùng khi yêu cầu đầu còn chạy trả `409 in_progress`.
- **Hạn mức:** chỉ bài tạo thành công mới tính. Yêu cầu đang chạy giữ chỗ nên bấm song song không vượt được giới hạn.
- **Điểm chỉ:** prompt yêu cầu số nguyên 0 đến 1000 (thang gốc của Gemini), server chia 1000. Câu trả lời rõ ràng là phân số (cả hai giá trị ≤ 1 và không nguyên) vẫn được nhận. Model hay trả sai thang khi không được nói rõ (đã gặp phân số, 0–100 và 0–1000), nên thang luôn được nêu trong prompt.
- **Cụm trọng tâm:** mỗi đồ vật có đúng một. Model quên đánh dấu hoặc đánh dấu nhiều thì server chọn cụm xuất hiện nguyên văn trong đoạn văn, nếu không có thì cụm đầu.
- **Kiểm tra kết quả:** cùng luật với `validateLesson` của app. Sai thì **sửa tối đa một lần** (chỉ gửi chữ, không gửi lại ảnh), vẫn sai thì `invalid_content`. Ngoại lệ: nếu phần ảnh đã đúng và **chỉ** đoạn văn thiếu cụm trọng tâm, server gọi thêm một lần chỉ-chữ để viết lại đoạn văn rồi ghép vào bài (tối đa 2 lần gọi nữa, vẫn tính vào trần `DAILY_GLOBAL_LIMIT`). Kết quả hợp lệ về hình dạng **không chứng minh** tiếng Anh, nghĩa Việt hay IPA đúng.
- **Ảnh:** server (thư viện `sharp`) **xoay ảnh đứng theo cờ EXIF** rồi mới xóa mọi metadata (EXIF/GPS, comment, text chunk), thu nhỏ còn tối đa 1600 px và luôn gửi JPEG cho model. Bước xoay là bắt buộc: ảnh chụp dọc bằng iPhone được lưu thành pixel nằm ngang kèm cờ xoay, app hiển thị ảnh đã xoay đứng, nên nếu model thấy ảnh nằm nghiêng thì mọi điểm nó trả về lệch 90 độ so với ảnh người dùng thấy. Server **không lưu ảnh**; chỉ lưu JSON kết quả 24 giờ để phát lại. Ảnh vẫn đi qua 9Router tới nhà cung cấp model đang được chọn, nên chính sách riêng tư trong app phải khớp với các nhà cung cấp đó.
- **Log:** mỗi sự kiện một dòng JSON (mã bản cài đã băm, model, token, độ trễ). Không ghi ảnh, nội dung bài hay token.
- **Định danh:** token theo bản cài. Xóa app rồi cài lại sẽ có token mới và hạn mức mới, nên đây **không** phải bảo vệ chống lạm dụng đầy đủ. Trần `DAILY_GLOBAL_LIMIT` và giới hạn theo IP giảm thiểu rủi ro chi phí.
- **Mức độ/giọng:** prompt cố định ở trình độ A1–A2 và IPA General American.
- **IPA** do model sinh và chưa được đối chiếu từ điển; cần bước kiểm chứng riêng trước khi phát hành (spec mục 10.2).

## Triển khai

1. Đặt 9Router ở nơi **chỉ server này gọi được** (mạng nội bộ / firewall). Đặt key 9Router trong secret của nền tảng, không trong repo.
2. Build và chạy bằng Docker (chưa được thử build trong môi trường phát triển hiện tại):
   ```sh
   docker build -t easylanguages-server server
   docker run -p 8080:8080 -v el-data:/data --env-file server/.env easylanguages-server
   ```
3. Đặt sau HTTPS (reverse proxy hoặc nền tảng host). Chạy **một instance**: SQLite và bộ giới hạn tốc độ nằm trong bộ nhớ/tệp cục bộ.
4. Kiểm tra: `curl https://<host>/healthz`, rồi chạy `npm run eval` với vài ảnh thật.

## Đánh giá chất lượng (spec mục 18.2)

```sh
SERVER_URL=https://<host> npm run eval -- ./photos ./report.md
```

So sánh model trên cùng ảnh và cùng prompt: `npm run compare -- ./photos <model> [<model> ...]` (thêm `EXTRA_BODY='{"reasoning_effort":"low"}'` để thử tham số). Mỗi model một lần thử, không sửa lại, chấm điểm chỉ theo `labels.json`.

Script gửi từng ảnh trong thư mục và ghi báo cáo có ô tick cho người chấm: nhãn đúng, điểm nằm trên đồ vật, cụm tự nhiên, IPA đúng, đoạn văn ổn. Nó không tự chấm đúng/sai, trừ điểm: nếu có `photos/labels.json` (tạo bằng `eval/label.html`, mở bằng trình duyệt, kéo khung quanh đồ vật, chạy trên máy bạn) thì nó kiểm tra điểm của model có nằm trong khung bạn vẽ cho cùng tên đồ vật không và in `points on target X/Y`. Cần đo riêng cho từng model nằm trong nhóm xoay của 9Router.

## Cấu trúc

`src/app.ts` routes · `service.ts` quota/idempotency/sửa lỗi · `router-client.ts` gọi 9Router · `validate.ts` luật kiểm tra · `prompts.ts` · `store.ts` SQLite (`node:sqlite`) · `image.ts` xoay đứng, xóa metadata, thu nhỏ · `eval/` script chạy thử và đánh giá.
