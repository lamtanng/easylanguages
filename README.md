**Easy Languages — bản thử Flutter + widget iPhone**

Bản thử gồm 3 cụm có nghĩa Việt và IPA, phát âm giọng Mỹ thường/chậm, lưu/bỏ lưu bằng SQLite/Drift, chọn cụm hiển thị đầu tiên trên widget và mở đúng cụm từ widget. Nội dung mẫu được tạo khi database khởi tạo lần đầu; mở lại app không tự khôi phục các cụm đã bỏ lưu.

App dùng Flutter/Riverpod/go_router. Widget iOS là target SwiftUI/WidgetKit thật, được nhúng vào Runner, chia sẻ snapshot JSON có version qua App Group. Widget có màn hình khóa dạng chữ nhật và home-screen dạng nhỏ; lịch đề nghị luân phiên 8 giờ một cụm, do iOS quyết định thời điểm thực hiện. Android chạy phần app; bản thử này chưa có widget Android.

Đây là prototype để kiểm chứng lưu dữ liệu, TTS, widget và workflow build. **Chuỗi bài từ ảnh** đã có phần giao diện và lưu trữ: chụp/chọn ảnh → xem trước → "Tạo bài học" → ảnh có nhãn chạm được, thẻ từ + 2 cụm, đoạn văn (in đậm cụm trọng tâm, dịch và IPA thu gọn, nghe cả đoạn) → bỏ đồ vật sai và tạo lại đoạn văn → chọn cụm và lưu → thư viện bài học. Cụm đã chọn vào bộ cụm đã lưu nên widget dùng được ngay.

**AI thật qua backend:** thư mục `server/` là backend (Node/TypeScript) gọi 9Router, xem `server/README.md`. App chỉ gọi backend khi `BACKEND_URL` trong `dart_defines.json` có giá trị (địa chỉ **HTTPS**; iOS chặn HTTP thường). Để trống thì app dùng `MockLessonGenerator` (bài mẫu cố định, có ghi chú rõ trong app). Với backend, app tự đăng ký một token theo bản cài, lưu trong Keychain (tồn tại cả khi xóa và cài lại app), hiển thị số lượt còn lại và giải thích từng loại lỗi. Backend chưa được thử với model thật. **Giọng đọc:** khi có `BACKEND_URL`, nút nghe phát giọng Kokoro do server sinh (cần `TTS_ENABLED=true` ở server, xem `server/README.md`), và tự dùng giọng của thiết bị nếu server chưa có audio, tắt giọng đọc hoặc mất mạng. Thêm `"SERVER_VOICE": "false"` vào `dart_defines.json` để luôn dùng giọng thiết bị. **Mở app:** lần đầu có 2 trang chào mừng (Bỏ qua được; quyền camera chỉ hỏi lúc mở camera). Trang chủ chỉ có một việc: chưa có bài thì "Chụp ảnh" (bài mẫu nằm sau liên kết), có bài thì bài gần nhất, 2 bài trước đó và nút "Chụp ảnh mới". Thư viện đầy đủ ở "Xem tất cả", widget và tốc độ nghe ở biểu tượng cài đặt; không còn thanh tab. **Màn kết quả:** ảnh full màn hình với tên trên mỗi đồ vật; chạm một tên thì thanh dưới hiện cụm với ba nút Nghe mẫu · Nói · Bỏ qua. Nút Nói ghi giọng người học (gói `record`, cần quyền micro, bản ghi chỉ nằm trên máy) để nghe lại và so với giọng mẫu. "Đoạn văn" là màn riêng (Tiếng Anh/Song ngữ/Tiếng Việt, nghe cả đoạn, lưu). Cần chạy `flutter pub get` vì có thêm các gói `audioplayers` và `record`. Daily set theo ngày, tìm kiếm không dấu và onboarding chưa thuộc bản thử này. Nội dung mẫu chưa phải bộ dữ liệu phát hành đã có người duyệt ngôn ngữ.

Kiểm tra đã chạy trên Windows ngày 15/12/2026: `flutter analyze` không có lỗi/cảnh báo; 54 test Dart đều qua (database thật và migration, lưu bài, luồng tạo bài, client gọi backend với server giả, contract với file mẫu của server, widget, deep link, chữ lớn); `server/`: `tsc` sạch và 50 test qua (`cd server && npm test`). Workflow `ios-unsigned-ipa` mới thêm, chưa chạy trên Codemagic và chưa được parse bằng công cụ YAML. Chưa compile Swift/Xcode, chạy workflow cloud, build Docker, thử với 9Router/model thật hoặc nghiệm thu camera/TTS/widget trên iPhone.

**Chạy kiểm tra trên Windows**

Project dùng Flutter **3.50.0**, Dart **3.14.0**; dependencies được khóa trong `pubspec.lock`. Flutter 3.50 tách Material UI thành package `material_ui`, nên project dùng import tương ứng thay cho import đã deprecated.

Trong workspace đã chuẩn bị SDK portable tại `%USERPROFILE%\.local\share\easylanguages-tools\flutter`, cùng Git portable. Không thay đổi PATH toàn hệ thống. Script dưới đây tìm SDK đó, hoặc dùng Flutter có sẵn trong PATH trên máy khác:

```powershell
.\tool\flutter.ps1 pub get --enforce-lockfile
.\tool\flutter.ps1 analyze
.\tool\flutter.ps1 test
.\tool\flutter.ps1 devices
.\tool\flutter.ps1 run -d <android-emulator-id>
```

Android emulator cần cài riêng Android SDK. Windows không build/run iOS trực tiếp; dùng workflow Codemagic bên dưới. Kiểm tra Flutter trên Windows không chứng minh widget/TTS đã chạy trên iPhone.

**Build iOS không cần signing trước**

1. Đưa repo lên Git provider do bạn quản lý và kết nối repo với Codemagic.
2. Chọn workflow `ios-verify` trong `codemagic.yaml`.
3. Workflow chạy analyze/test Dart, kiểm tra cấu trúc Xcode bằng Ruby, compile và chạy test Swift cho snapshot/timeline/deep link, rồi build iOS release bằng `--no-codesign`.

Artifact `Runner.app` của workflow này chưa ký, không thể cài trực tiếp lên iPhone. Muốn có file `.ipa` để cài bằng Sideloadly (Apple ID miễn phí), chạy workflow `ios-unsigned-ipa` và tải `app-unsigned.ipa`; widget sẽ không có dữ liệu vì Apple ID miễn phí không tạo được App Group. Nó dùng để xác nhận native app + extension compile được. Tác vụ này chưa được chạy từ môi trường Windows hiện tại.

**Chuẩn bị bản cài iPhone**

Cần Apple Developer Program và iPhone đã đăng ký UDID. Không gửi private key hoặc certificate vào chat hay commit chúng vào repo.

Trong Apple Developer, tạo:

| Loại | Ví dụ — thay `yourcompany` bằng định danh của bạn |
|---|---|
| App ID | `com.yourcompany.easylanguages` |
| Widget extension App ID | `com.yourcompany.easylanguages.PhraseWidget` |
| App Group | `group.com.yourcompany.easylanguages` |

Bật App Groups và gắn **cùng một group cho cả hai App ID**. Đăng ký iPhone trước khi tạo provisioning profiles. Cả Runner và PhraseWidget đều cần profile hỗ trợ App Group đó.

Cập nhật `APP_BUNDLE_ID` và `APP_GROUP_ID` trong workflow `ios-device`. Workflow cố ý dừng nếu còn bundle ID ví dụ. Tạo environment group `apple_signing` trên Codemagic, đánh dấu các giá trị nhạy cảm là secret:

- `APP_STORE_CONNECT_ISSUER_ID`
- `APP_STORE_CONNECT_KEY_IDENTIFIER`
- `APP_STORE_CONNECT_PRIVATE_KEY` — nội dung khóa API `.p8`, với quyền phù hợp để quản lý signing.
- `CERTIFICATE_PRIVATE_KEY` — khóa riêng PEM của certificate ký app; đây là khóa khác với API `.p8`.

Workflow lấy/tạo Ad Hoc profiles cho cả app và extension, cấu hình signing rồi xuất IPA. Không tự publish App Store/TestFlight. Cài artifact qua trang phân phối của Codemagic trên iPhone đã đăng ký. Nếu dùng profile có sẵn, bảo đảm profile được tạo lại sau khi thêm App Group hoặc thiết bị.

Hướng dẫn chính thức: [Codemagic signing](https://docs.codemagic.io/yaml-code-signing/signing-ios/), [home_widget App Group](https://docs.page/ABausG/home_widget/setup/ios).

**Nếu có Mac để chạy trực tiếp**

Từ thư mục gốc, cập nhật đồng thời cấu hình native và Dart:

```sh
dart run tool/configure_ios.dart com.yourcompany.easylanguages group.com.yourcompany.easylanguages
flutter pub get --enforce-lockfile
flutter run -d <iphone-id> --dart-define-from-file=dart_defines.json
```

Mở `ios/Runner.xcworkspace` trong Xcode để chọn Development Team cho cả Runner và PhraseWidget. Target iOS tối thiểu là 16.0. `dart_defines.json` và `Prototype.xcconfig` chứa identifier, không chứa secret; hai file phải dùng cùng App Group. Luôn truyền file Dart defines khi dùng group riêng.

**Nghiệm thu trên iPhone**

- Tạo bài từ ảnh (cần máy thật): "Tạo bài từ ảnh" → Chụp ảnh, cấp quyền camera khi được hỏi. Thử từ chối quyền: app phải giải thích và cho chọn ảnh có sẵn. Thử chụp ngang/dọc rồi kiểm tra các khung nhãn nằm đúng vị trí trong ảnh. Lưu bài, tắt hẳn app, mở lại: bài và ảnh vẫn còn trong tab "Bài học". Nội dung bài là mẫu cố định.
- Mở app: thấy 3 cụm mẫu; không tự phát âm.
- Nghe từng cụm; chọn cụm khác thì dừng cụm trước. Kiểm tra thường/chậm, silent mode và khi đưa app về nền. Thiếu voice en-US phải báo rõ; offline audio phụ thuộc voice có sẵn.
- Bỏ lưu một cụm, đổi tốc độ nghe, tắt/mở app: lựa chọn vẫn giữ.
- Mở chi tiết một cụm, chọn “Hiển thị cụm này trên widget”.
- Nhấn giữ màn hình khóa → Tùy chỉnh → Màn hình khóa → vùng widget → Easy Languages → widget chữ nhật.
- Kiểm tra cụm, nghĩa Việt, IPA có đọc được trên máy; nội dung dài không bị cắt thành nghĩa sai.
- Chạm widget lúc app đang mở và sau khi vuốt đóng app: mở đúng cụm. Không tự phát âm.
- Bỏ lưu cụm đang hiển thị: widget yêu cầu reload; nếu snapshot cũ vẫn còn, deep link mở lời giải thích và nút về thư viện.
- Bỏ lưu cả 3 cụm: widget hiển thị lời mời lưu cụm. Lưu lại một cụm: dữ liệu hoạt động trở lại.
- Quan sát thay đổi theo timeline khi app không mở; không yêu cầu iOS cập nhật đúng từng phút.

Integration smoke test trên thiết bị đã cấu hình:

```sh
flutter test integration_test/prototype_test.dart -d <device-id> --dart-define-from-file=dart_defines.json
```

Test này chỉ kiểm tra app mở database thật và điều hướng tới hướng dẫn widget. Việc hiển thị trên màn hình khóa và phát âm cần nghiệm thu bằng tai/mắt trên iPhone.

**Các file chính**

- `lib/data/study_repository.dart`: schema SQLite, seed một lần, lưu và chọn cụm.
- `lib/state/study_controller.dart`: trạng thái UI, phân biệt lỗi lưu với lỗi widget.
- `lib/services/`: TTS và cầu nối home_widget.
- `lib/ui/screens.dart`: danh sách cụm, chi tiết, hướng dẫn widget, trạng thái rỗng/lỗi.
- `lib/ui/lesson_screens.dart`, `lib/state/lesson_controller.dart`: luồng tạo bài từ ảnh, chi tiết bài, thư viện.
- `lib/domain/lesson.dart`: mô hình bài học và bộ kiểm tra nội dung AI trước khi hiển thị.
- `lib/data/lesson_repository.dart`: bảng bài học (schema v2, có migration từ v1), lưu một transaction, xóa giữ cụm còn dùng.
- `lib/services/image_service.dart`: camera/thư viện ảnh (`image_picker`) và lưu ảnh vào thư mục app.
- `ios/PhraseWidget/`: UI WidgetKit, đọc snapshot, timeline và URL mở app.
- `test/fixtures/widget_snapshot.json`: contract chung được kiểm tra từ cả Dart và Swift.
- `codemagic.yaml`: workflow unsigned verification và signed Ad Hoc.

Ảnh/bài học cá nhân không được gửi đi trong bản thử. Thư viện lưu local; chưa có backup/sync hoặc cam kết phục hồi sau khi gỡ app.
