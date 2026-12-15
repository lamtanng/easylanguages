**Đánh giá tech stack cho English Phrase App — 17/11/2026**

Đầu vào: `english_phrase_app_spec_v0_1.md`; người phát triển dùng Windows + iPhone và quen Flutter/Dart. Đây là đề xuất kiến trúc dựa trên tài liệu chính thức được tra cứu ngày 17/11/2026, chưa phải kết quả benchmark hoặc quyết định thay thế spec. Chưa chạy thử trên thiết bị, gọi model trả phí hay triển khai dịch vụ.

**Đề xuất chính: Flutter, phát hành iOS trước, dữ liệu bài học lưu local.**

| Thành phần | Lựa chọn đề xuất | Lý do theo sản phẩm |
|---|---|---|
| App | Flutter + Dart, kênh stable | Tận dụng kinh nghiệm sẵn có; chia sẻ phần lớn app khi thêm Android |
| State và điều hướng | Riverpod + go_router | Quản lý các trạng thái tạo/lưu/nghe; mở cụm từ deep link |
| Dữ liệu trên máy | SQLite qua Drift | Bài, cụm, lựa chọn học, daily set có quan hệ; cần transaction và migration |
| Ảnh | image_picker + file trong thư mục ứng dụng | Camera/picker hệ thống đúng phạm vi spec; ảnh tách khỏi database |
| Phát âm | flutter_tts, một accent en-US ban đầu | Dùng TTS hệ điều hành; tránh chi phí audio theo mỗi lượt nghe |
| Widget iOS | SwiftUI + WidgetKit, home_widget làm cầu nối | Chủ động layout màn hình khóa, timeline, App Group và deep link |
| Backend | Supabase Edge Functions, TypeScript + schema validation | Một nơi chạy API gọi AI, kiểm tra đầu vào và trả model nội dung của app |
| Trạng thái server | Supabase Postgres + anonymous Auth | Giữ request, quota, usage và định danh phiên; không bắt người dùng đăng ký |
| AI thử nghiệm đầu | Gemini 3.5 Flash-Lite, paid API | Ứng viên chi phí thấp; phải qua bộ đánh giá ảnh, ngôn ngữ và IPA |
| Build iOS | Codemagic trên macOS runner; TestFlight/Ad Hoc | Build và ký app khi máy làm việc là Windows |
| Kiểm thử | flutter_test, integration_test, Deno test; kiểm tra widget trên iPhone | Kiểm tra logic dữ liệu và hành vi hệ điều hành ở đúng môi trường |

Riverpod hỗ trợ state bất đồng bộ; go_router hỗ trợ deep link. Đây là lựa chọn mặc định hợp lý, không cần chuyển nếu dự án sau này có convention tương đương đã dùng tốt. [Riverpod](https://pub.dev/packages/flutter_riverpod), [go_router](https://pub.dev/packages/go_router).

**Flutter phù hợp nhất với kinh nghiệm hiện có, nhưng Windows là một đánh đổi thực tế.**

| Phương án | Lợi thế trong trường hợp này | Chi phí/giới hạn | Kết luận |
|---|---|---|---|
| Flutter + widget native | Quen Dart; app và dữ liệu dùng chung cho iOS/Android | Widget cần SwiftUI; build/debug iOS cần công cụ macOS | Ưu tiên |
| React Native + Expo | Build cloud và development client thuận tiện cho Windows; dùng TypeScript | Phải học/chuyển hệ sinh thái; widget vẫn có runtime và layout riêng | Phương án thay thế nếu tuyệt đối không có quyền truy cập Mac và vòng sửa/test Flutter quá chậm |
| SwiftUI native | App và widget cùng hệ sinh thái Apple | Cần học Swift, dùng Xcode; Android là một app khác | Chỉ ưu tiên nếu quyết định iOS lâu dài và sẵn sàng chuyển công cụ |

Không có cơ sở để cho rằng hiệu năng Flutter hay React Native là nút thắt với vài box, thẻ học và đoạn văn. Đây là đánh giá theo độ phức tạp UI trong spec; latency AI, chất lượng nội dung và workflow thiết bị đáng ưu tiên hơn.

Flutter hướng dẫn phát triển iOS bằng Xcode. Codemagic hỗ trợ tự tạo certificate/provisioning profile mà không yêu cầu máy Mac cá nhân; widget extension cần profile riêng. Cloud build giải quyết tạo binary, không cung cấp trải nghiệm sửa SwiftUI, đặt breakpoint và hot reload Flutter trực tiếp trên iPhone từ Windows như một máy Mac phát triển. [Flutter iOS setup](https://docs.flutter.dev/platform-integration/ios/setup), [Codemagic signing](https://docs.codemagic.io/flutter-code-signing/ios-code-signing/).

Workflow đề xuất: phát triển Dart/UI và chạy test trên Windows, dùng Android emulator cho vòng sửa UI nhanh, sau đó build iOS bằng Codemagic và nghiệm thu trên iPhone. Emulator Android không xác nhận được camera, TTS hoặc widget iOS. Nên có quyền dùng một máy Mac khi thiết lập extension hoặc xử lý lỗi native; chưa cần mặc định mua máy ngay.

Nếu giới hạn là không thể dùng Mac ở bất kỳ giai đoạn nào, hãy so sánh một prototype Flutter qua CI với Expo development build trước khi xây app lớn. Tài liệu Expo hiện tại hỗ trợ accessory widgets màn hình khóa iOS và widgets Android, nhưng không chạy phần này trong Expo Go; widget không dùng state/hooks/runtime của app. Vì vậy nhận định “Expo không làm được widget” đã không còn phù hợp với tài liệu đang công bố. [Expo Widgets](https://docs.expo.dev/versions/latest/sdk/widgets/), [Expo development build trên iPhone](https://docs.expo.dev/tutorial/eas/ios-development-build-for-devices/).

**iOS trước vì có iPhone để nghiệm thu và widget màn hình khóa là phần cốt lõi.**

home_widget không biến Flutter UI thành widget native có đầy đủ mọi hành vi. Package chủ yếu hỗ trợ chia sẻ dữ liệu và yêu cầu cập nhật; phần widget iOS viết bằng SwiftUI. Dùng `accessoryRectangular` cho màn hình khóa, với nội dung ngắn: cụm, nghĩa và IPA. Cả app và extension phải cấu hình cùng App Group. [home_widget](https://pub.dev/packages/home_widget), [thiết lập iOS](https://docs.page/ABausG/home_widget/setup/ios), [lock-screen widgets](https://docs.page/ABausG/home_widget/features/ios-lock-screen).

Thiết kế đề xuất:

- App lưu bài học trong Drift; xuất một payload nhỏ có version, cụm, nghĩa, IPA, ID nguồn và dữ liệu cần cho lịch hiển thị sang App Group.
- Widget đọc payload hoàn chỉnh; không phụ thuộc Flutter đang chạy và không gọi AI.
- TimelineProvider có thể chuẩn bị lịch từ dữ liệu đã chia sẻ. Quy tắc chọn cụm phải nhất quán với daily set trong app, gồm ngày và múi giờ; không dựa vào giả định Dart luôn được chạy nền lúc nửa đêm.
- Khi lưu/xóa/chọn cụm, cập nhật snapshot rồi yêu cầu reload. Deep link vẫn kiểm tra dữ liệu còn tồn tại nếu widget chưa được hệ điều hành làm mới.
- Thử cụm dài, IPA, chữ Việt và cỡ chữ lớn trên iPhone thực tế; nếu không đủ diện tích thì chọn cụm ngắn phù hợp theo spec.

WidgetKit quyết định thời điểm thực thi và có ngân sách reload; timeline không phải cam kết refresh chính xác theo phút. [Apple WidgetKit](https://developer.apple.com/documentation/widgetkit/keeping-a-widget-up-to-date).

Android có hỗ trợ lock-screen widgets trong AOSP được Google công bố từ chu kỳ Android 16 QPR1, nhưng OEM có thể tùy biến cách kích hoạt trải nghiệm. Không suy từ phiên bản Android thành bảo đảm hỗ trợ giống nhau trên mọi máy. Thêm Android sau, dùng widget native và test đúng thiết bị mục tiêu. [Android lock-screen FAQ](https://android-developers.googleblog.com/2025/03/widgets-on-lock-screen-faq.html).

**SQLite local và Postgres server có hai nhiệm vụ khác nhau.**

Drift phù hợp với quan hệ Lesson–Phrase, lựa chọn học, xóa có kiểm soát và daily set. Có typed queries, reactive streams, transaction và công cụ migration. So với sqflite trực tiếp, đổi lại một ít code generation để giảm việc tự parse dữ liệu và quản lý truy vấn. [Drift](https://drift.simonbinder.eu/).

Đề xuất lưu bền bài, nội dung và ảnh đã lưu trên máy; tìm kiếm và daily set chạy local. Tạo thêm cột tìm kiếm đã chuẩn hóa dấu tiếng Việt; với thư viện MVP chưa cần một search service. Copy ảnh được chọn/chụp sang vùng lưu bền trước khi báo lưu thành công: image_picker có thể trả ảnh trong cache tạm. [image_picker](https://pub.dev/packages/image_picker).

Server giữ identity, quota, trạng thái request, usage và kết quả tạm có thời hạn để phục hồi response bị mất. TTL của kết quả phải ít nhất bao phủ cửa sổ idempotency; công bố thời hạn giữ dữ liệu. Thư viện bài đã lưu vẫn do thiết bị quản lý. Thiết kế này không cần đồng bộ SQLite–Postgres, không ngầm có backup hay phục hồi sau khi gỡ app.

**Supabase là lựa chọn mặc định để giảm công tự ghép backend.**

| Backend | Khi phù hợp | Đánh giá cho MVP này |
|---|---|---|
| Supabase | Muốn Auth, SQL, Functions và dashboard trong một dịch vụ | Ưu tiên; dữ liệu quota/request phù hợp transaction SQL |
| Cloudflare Workers + D1 | Ưu tiên chi phí nền thấp, sẵn sàng tự thiết kế provisioning/token và vận hành API | Đáng chọn nếu chênh lệch tiền cố định quan trọng hơn công triển khai |
| Firebase | Team đã quen Firebase, cần App Check và đồng bộ mobile sớm | Có thể dùng; phần sync Firestore chưa tạo lợi ích rõ cho MVP lưu local |

Cloudflare Workers Paid bắt đầu khoảng $5/tháng; D1 tính theo usage trong/vượt phần bao gồm. Supabase Pro bắt đầu $25/tháng; Free có thể bị pause sau một tuần không hoạt động. Đây là giá nền, không phải tổng chi phí app. [Workers pricing](https://developers.cloudflare.com/workers/platform/pricing/), [D1 pricing](https://developers.cloudflare.com/d1/platform/pricing/), [Supabase pricing](https://supabase.com/pricing/).

Firestore có offline cache và sync, nhưng xung đột nhiều thay đổi cùng document dùng last-write-wins; chọn dịch vụ vẫn cần thiết kế ngữ nghĩa xóa/conflict nếu thêm sync sau này. Firebase App Check có lợi thế tích hợp attestation và dùng được với custom backend. [Firestore offline](https://firebase.google.com/docs/firestore/manage-data/enable-offline), [App Check](https://firebase.google.com/docs/app-check).

Với Supabase, API đầu tiên chỉ cần tạo bài, đọc trạng thái request, tạo lại đoạn và đọc quota. TypeScript trong Edge Function đủ cho việc gọi API bên ngoài; xử lý ảnh nặng không nên đưa vào đây. Giới hạn CPU hiện công bố là 2 giây/request, tách biệt với thời gian chờ I/O; wall time cũng có giới hạn theo gói. Chuẩn hóa/nén ảnh phía app và giới hạn request phía server. [Edge Function limits](https://supabase.com/docs/guides/functions/limits).

Một anonymous session giúp không có màn đăng ký nhưng vẫn có principal server để áp quota. Nó không chứng minh một người duy nhất: cài lại hoặc tạo identity mới có thể lách hạn mức. Cần rate limit, chống spam signup, giới hạn request đồng thời và ngân sách tổng; beta đóng có thể dùng mã mời. Khi mở rộng, cân nhắc App Attest trên iOS. [Supabase anonymous auth](https://supabase.com/docs/guides/auth/auth-anonymous), [Apple App Attest](https://developer.apple.com/documentation/devicecheck/establishing-your-app-s-integrity).

Đề xuất xử lý quota bằng thao tác atomic phía Postgres: giữ chỗ một lượt và dự phòng ngân sách trước khi gọi provider, chốt lượt khi bài hợp lệ, trả lại lượt sản phẩm nếu thất bại; chi phí provider vẫn ghi sổ. Unique key theo principal + requestId và kiểm tra payload để chống gọi lặp. Request đang ở trạng thái không rõ sau timeout không được tự gọi AI lại ngay. Idempotency của app không bảo đảm provider chỉ tính tiền một lần khi kết nối bị đứt.

Bắt đầu bằng request HTTP có timeout rõ và lưu trạng thái/result; chỉ thêm queue bền khi cần hoàn tất job bất chấp client disconnect hoặc thử nghiệm chứng minh xử lý quá dài. API key AI và quyền service-role chỉ ở server; kiểm tra ownership mọi thao tác, kể cả khi Functions dùng quyền bỏ qua RLS.

**AI là lựa chọn cần benchmark; framework không giải quyết chất lượng học.**

Gemini có hướng dẫn object detection với box chuẩn hóa và structured output qua JSON Schema. Đó là lý do chọn họ model này để thử đầu tiên, không phải bằng chứng đạt ngưỡng nhận diện/IPA của spec. Chuyển tọa độ provider về model chuẩn của app và kiểm tra ảnh đã chuẩn hóa hướng. [Image understanding](https://aistudio.google.com/docs/image-understanding), [Structured outputs](https://aistudio.google.com/docs/structured-output).

Ứng viên đầu: `gemini-3.5-flash-lite`, đang được tài liệu liệt kê là stable. Không khởi tạo dự án mới bằng cách mặc định chọn Gemini 2.5 Flash: tài liệu hiện báo model đó deprecated và dự kiến chuyển routing từ 01/12/2026. [Model hiện tại](https://aistudio.google.com/docs/models/gemini-3.5-flash-lite), [pricing/deprecation notice](https://aistudio.google.com/docs/pricing#gemini-2.5-flash).

Thử một request tạo toàn bộ kết quả: 3 vật, mỗi vật 2 cụm, đoạn văn, nghĩa và IPA. Validate cấu trúc, số lượng, tọa độ, ID liên kết và phrase occurrences trước khi hiển thị. Sau đó đánh giá riêng chất lượng ngôn ngữ. Chỉ thêm một request sửa có giới hạn khi cần; nếu chất lượng định vị và nội dung cần hai model khác nhau thì mới tách pipeline. Chạy cùng 50 ảnh của spec qua ứng viên này và một model vision mạnh hơn, so chất lượng, p95 và chi phí trên bài hợp lệ.

Với ảnh cá nhân, dùng paid service có điều khoản dữ liệu phù hợp. Điều khoản Gemini paid nói không dùng prompt/response để cải thiện sản phẩm, nhưng vẫn có lưu tạm phục vụ phát hiện lạm dụng; không được diễn đạt thành “không lưu ảnh”. Một điều kiện cần chốt trước phát hành: Gemini Developer API hiện hạn chế API client hướng đến hoặc có khả năng được người dưới 18 tuổi sử dụng. Nếu sản phẩm phục vụ học sinh, cần đánh giá lại kênh/provider và điều khoản tương ứng; đề xuất model trên chưa phải phê duyệt cho đối tượng đó. [Gemini API terms](https://aistudio.google.com/docs/terms).

**TTS và IPA cần hai giải pháp riêng.**

flutter_tts hỗ trợ liệt kê/chọn voice, tốc độ, phát/dừng và cấu hình audio session iOS. Chọn en-US ban đầu, lưu accent trên từng bài, kiểm tra voice thực sự khả dụng. Offline audio chỉ được cam kết với voice đã có trên thiết bị và đã test; thay đổi tốc độ không tạo lại nội dung. [flutter_tts](https://pub.dev/packages/flutter_tts).

IPA: đề xuất một lexicon en-US đã kiểm tra cho từ phổ biến, kèm lớp kiểm chứng IPA cụm/câu do model tạo. CMUdict là một nguồn tham chiếu có thể đánh giá, nhưng dùng bộ ký hiệu kiểu ARPAbet, cần chuyển đổi và kiểm tra; không cung cấp sẵn phiên âm ngữ cảnh hoàn chỉnh cho mọi câu. Bản thân nguồn cũng không bảo đảm tuyệt đối chính xác. [CMUdict](https://github.com/cmusphinx/cmudict), [phone symbols](https://raw.githubusercontent.com/cmusphinx/cmudict/master/cmudict.phones).

Không ghép IPA từng từ rồi coi đó là phiên âm câu đã đúng; phải xử lý nghĩa/cách đọc theo ngữ cảnh, trọng âm và quy ước phiên âm nhất quán. Bộ từ/cụm mẫu có người kiểm tra giúp đánh giá model, không thay thế toàn bộ nội dung động. Trường IPA chưa đạt kiểm tra có thể ẩn với trạng thái thiếu, nhưng luồng chuẩn P0 vẫn phải có IPA đúng trước khi tuyên bố MVP hoàn thành. Nguồn IPA và tiêu chuẩn kiểm chứng vẫn là một quyết định còn mở của sản phẩm.

**Ước lượng chi phí để so lựa chọn, chưa phải benchmark.**

Gemini 3.5 Flash-Lite Standard đang niêm yết $0.30/triệu token input và $2.50/triệu token output, gồm thinking tokens trong output. Giả sử một bài dùng tổng 2.000 input tokens đã gồm ảnh và 2.000 output tokens đã gồm thinking: chi phí một lượt là $0.0056. [Gemini pricing](https://aistudio.google.com/docs/pricing#gemini-3.5-flash-lite).

| Số bài hợp lệ/tháng | AI theo giả định trên | AI nếu cộng 20% dự phòng lỗi/sửa |
|---|---:|---:|
| 1.000 | $5.60 | $6.72 |
| 10.000 | $56.00 | $67.20 |

20% chỉ là kịch bản ngân sách. Đo usage thật, tỷ lệ hỏng và số request sửa để thay thế; giới hạn thinking/output và chất lượng có thể làm kết quả khác đáng kể. Chưa tính dịch vụ kiểm chứng IPA hoặc cloud TTS nếu bổ sung.

Chi phí khác:

- Supabase: Free để thử, Pro từ $25/tháng nếu dùng gói đó cho beta; có thể có phí vượt quota.
- Codemagic tài khoản cá nhân: 500 phút macOS M2 miễn phí/tháng; vượt mức $0.095/phút. Team không được mặc định hưởng 500 phút này. [Codemagic pricing](https://docs.codemagic.io/billing/pricing/).
- Apple Developer Program: $99/năm theo giá USD công bố, có thể khác theo khu vực; cần cho workflow ký/phân phối đã đề xuất. [Apple enrollment](https://developer.apple.com/programs/enroll/).
- Chưa tính thuế, máy Mac/thuê máy, công kiểm duyệt nội dung và thời gian chờ build. Với Flutter trên Windows, số vòng CI có thể đáng quan tâm hơn tiền gọi AI.

**Các thử nghiệm cần qua trước khi khóa kiến trúc.**

1. Build một Flutter app có widget extension bằng Codemagic, cài trên iPhone. Kiểm tra signing của cả hai target, App Group, cụm/nghĩa/IPA, deep link lúc app đóng, xóa nguồn và đổi ngày. Đây là thử nghiệm đầu tiên.
2. Chạy bộ 50 ảnh theo spec, lưu output, model/prompt version, latency, token usage và kết quả người đánh giá. Chọn model theo chi phí của bài đạt chất lượng.
3. Thử TTS với một bộ cụm/câu có trọng âm và từ đa cách đọc; kiểm tra accent, silent mode, tốc độ chậm, offline và âm thanh bị gián đoạn.
4. Kiểm tra lưu/xóa atomic, nhấn lặp, timeout, quota đồng thời và mất response sau khi provider đã xử lý. Không cần xây toàn bộ UI để thử các hành vi này.

Nếu Flutter + CI cho vòng phát triển chấp nhận được và widget qua kiểm tra trên iPhone, giữ Flutter. Nếu workflow chỉ dùng Windows gây chậm không chấp nhận được và không thể tiếp cận Mac, cân nhắc Expo trước khi đầu tư nhiều màn hình. Nếu AI/IPA chưa đạt thì thay chiến lược nội dung hoặc model; đổi mobile framework không xử lý được vấn đề đó.
