# Product specification & user stories — App học tiếng Anh theo cụm từ

Phiên bản: 0.1 — bản đề xuất để review  
Ngày: 16/11/2026  
Tên sản phẩm: chưa chốt  
Ưu tiên: nhanh triển khai, ít thành phần, chi phí vận hành thấp.

## 1. Tóm tắt sản phẩm

Ứng dụng giúp người Việt học từ vựng tiếng Anh theo cụm từ thông dụng, gắn với đồ vật và khung cảnh đời thực. Người dùng chụp/chọn ảnh; AI nhận diện một số đồ vật, đánh dấu trên ảnh và tạo nội dung gồm từ, cụm từ, nghĩa tiếng Việt, IPA và đoạn văn ngắn liên kết các nội dung đó. Người dùng nghe phát âm, lưu bài và gặp lại cụm từ mỗi ngày trên widget.

Vòng sử dụng: chụp/chọn ảnh → khám phá từ và cụm → đọc/nghe đoạn văn theo ngữ cảnh → lưu → gặp lại cụm trên widget.

Không có bài tập ghép câu, điền từ, chấm phát âm hoặc hội thoại trong MVP.

## 2. Trạng thái quyết định

| Hạng mục | Trạng thái |
|---|---|
| Học theo cụm từ là trọng tâm | Đã xác nhận |
| Ảnh có đánh dấu đồ vật và nội dung học liên quan | Đã xác nhận |
| Từ + cụm + đoạn văn liên kết, có nghĩa, IPA, phát âm | Đã xác nhận |
| Widget hiển thị cụm từ | Đã xác nhận |
| Chưa làm bài tập tự ghép câu | Đã xác nhận |
| Framework mobile, database, backend, nhà cung cấp AI/TTS | Chưa chốt |
| Offline đầy đủ, tài khoản, backup, đồng bộ | Chưa chốt |
| iOS trước, Android trước hay đồng thời | Chưa chốt |
| Các con số mặc định trong spec | Đề xuất; có thể điều chỉnh sau thử nghiệm |

Spec mô tả hành vi sản phẩm, không cam kết SQLite, Supabase, PostgreSQL, Flutter hoặc React Native. Không mặc định có tài khoản. Khi chưa chốt persistence, tiêu chí “lưu” chỉ yêu cầu dữ liệu còn sau khi đóng/mở app bình thường; không ngầm cam kết phục hồi sau khi xóa app hoặc đổi điện thoại.

## 3. Người dùng và nhu cầu

Người dùng chính: người Việt học tiếng Anh cơ bản, biết nghĩa của một số từ nhưng chưa biết các từ thường đi cùng nhau. Họ muốn bài học ngắn, liên quan tới đời sống và không cần tự chuẩn bị flashcard.

Nhu cầu:
- Nhìn một vật và biết cách gọi cùng các cụm dễ dùng.
- Nghe cách đọc của từ, cụm và đoạn văn.
- Thấy cùng một cụm trong ngữ cảnh để hiểu cách sử dụng.
- Gặp lại nội dung đã học trong lúc dùng điện thoại hằng ngày.
- Tránh nội dung quá dài, sai nghĩa hoặc vượt trình độ.

Không định vị MVP như khóa học hoàn chỉnh hay công cụ bảo đảm giao tiếp thành thạo.

## 4. Phạm vi phiên bản đầu

### 4.1 P0 — bắt buộc

- Giao diện tiếng Việt; ngôn ngữ học là tiếng Anh.
- Chụp ảnh bằng camera hệ thống hoặc chọn một ảnh có sẵn.
- Nhận diện đề xuất 3 đồ vật/ảnh, tối đa 5 nếu cấu hình thử nghiệm cho phép.
- Khung chữ nhật hoặc điểm/nhãn gắn đúng đồ vật; ưu tiên khung nếu đạt chất lượng.
- Chạm nhãn để mở thẻ từ và 2 cụm thông dụng.
- Nghĩa Việt theo ngữ cảnh, IPA, phát âm cho từ và cụm.
- Đoạn văn A1–A2, khoảng 3–4 câu; có dịch Việt, IPA và nghe cả đoạn.
- Chọn cụm muốn học; lưu bài học.
- Danh sách bài học và cụm đã lưu; xem lại, tìm kiếm cơ bản, xóa.
- Bộ cụm hôm nay mặc định 3 cụm; widget hiển thị 1 cụm/lần.
- Chạm widget mở đúng cụm/bài học.
- Xử lý quyền truy cập, lỗi mạng/AI/TTS, ảnh không có vật phù hợp.
- Giới hạn lượt tạo bài phía server và theo dõi chi phí khi mở beta.

### 4.2 P1 — sau khi vòng học chính ổn

- Nút đánh dấu “Muốn xem lại” hoặc “Đã quen”.
- Điều chỉnh số cụm/ngày: 3 hoặc 5.
- Chỉnh tên vật rồi tạo lại nội dung liên quan.
- Ảnh ví dụ có bài soạn sẵn để thử trước khi cấp quyền.
- Tải bài học và ảnh để học offline theo phạm vi đã chốt.
- Thông báo nhắc học do người dùng bật.

### 4.3 Ngoài MVP

Tài khoản, đồng bộ nhiều thiết bị, cloud backup, thanh toán, social/chia sẻ công khai, bảng xếp hạng, spaced repetition phức tạp, bài tập ghép câu/quiz, sửa bài tự do, AI chat, chấm phát âm, video, AR/camera realtime, nhận diện mọi vật trong ảnh, khoanh contour/segmentation chính xác, nhiều ngôn ngữ học.

Các mục ngoài MVP không phải đã bị loại vĩnh viễn.

## 5. Nguyên tắc nội dung

1. Cụm từ là đơn vị học và đơn vị hiển thị trên widget.
2. Từ riêng lẻ là điểm vào để khám phá cụm, không phải nội dung duy nhất.
3. Chỉ 2 cụm/đồ vật trong MVP; tránh nhiều biến thể đồng nghĩa gây quá tải.
4. Chọn cụm đúng nghĩa của đồ vật trong ảnh, thông dụng và dùng được ở A1–A2.
5. Phân biệt cụm danh từ (a cup of tea), cụm động từ (drink some tea), cụm giới từ (at my desk).
6. Không phải cụm động từ nào cũng là phrasal verb; không gắn nhãn học thuật sai.
7. Cụm có thể là cách dùng liên quan tới vật, không khẳng định hành động đó đang diễn ra trong ảnh.
8. Đoạn văn là tình huống học lấy cảm hứng từ ảnh. Không khẳng định suy đoán như nghề nghiệp, quan hệ, ý định hay chất lỏng trong cốc là sự thật đã nhìn thấy.
9. Không nhồi tất cả cụm vào một đoạn văn thiếu tự nhiên.
10. IPA và giọng audio phải cùng chuẩn giọng được chọn; không hiển thị cách viết “phiên âm kiểu Việt”.

## 6. Mô hình nội dung của một bài

Một bài học gồm:
- Ảnh nguồn và ảnh hiển thị đã chuẩn hóa hướng.
- Các đồ vật nhận diện: tên, vùng, nghĩa theo ảnh, trạng thái giữ/bỏ.
- Mỗi đồ vật có một từ chính và 2 cụm học.
- Mỗi từ/cụm có nội dung tiếng Anh, nghĩa Việt, IPA, tham số phát âm.
- Một cụm/đồ vật được chọn làm cụm trọng tâm trong đoạn văn.
- Đoạn văn tiếng Anh, bản dịch Việt, IPA theo câu và danh sách cụm đã sử dụng.
- Thời điểm tạo, trạng thái lưu và phiên bản nội dung.

Ví dụ (chỉ minh họa luồng, không dùng làm bộ dữ liệu phát hành chưa kiểm chứng):
- desk → at my desk; work at a desk
- laptop → use my laptop; open my laptop
- cup → a cup of tea; drink a cup of tea

Đoạn văn:
“I sit at my desk in the morning. I use my laptop to check my emails. I drink a cup of tea before I start working.”

Các cụm trọng tâm: at my desk; use my laptop; drink a cup of tea.
Các cụm còn lại vẫn ở thẻ học, không bắt buộc có trong đoạn văn.

Quy tắc chọn cụm: mặc định 1 cụm/đồ vật được đánh dấu trọng tâm. Người dùng có thể chọn thêm cụm để lưu mà không phải tạo lại đoạn văn. UI chỉ in đậm cụm thực sự xuất hiện trong đoạn văn.

## 7. Luồng sử dụng chính

### 7.1 Lần đầu

Mở app → xem mô tả ngắn → chọn mục tiêu 3 cụm/ngày và giọng mặc định → vào trang chủ. Có thể bỏ qua cấu hình. Chỉ xin quyền camera/thư viện khi sử dụng, không xin đồng loạt lúc mở app.

### 7.2 Tạo bài từ ảnh

Chụp/chọn → xem trước → xác nhận “Tạo bài học” → xử lý → xem kết quả → bỏ vật sai nếu có → chọn cụm → lưu.

AI chỉ được gọi sau khi xác nhận ảnh. Chọn lại ảnh trước khi xác nhận không phát sinh lượt tạo bài.

### 7.3 Khám phá

Chạm nhãn trên ảnh → mở bottom sheet/thẻ → xem từ, IPA, nghĩa, 2 cụm → nghe từng mục → chọn cụm lưu. Chạm ngoài thẻ để quay lại ảnh.

Đoạn văn ở dưới ảnh; phần dịch và IPA mặc định thu gọn, có nút mở riêng.

### 7.4 Xem lại

Trang chủ → cụm hôm nay hoặc thư viện → mở bài/cụm → nghe và đọc → quay lại giữ vị trí cuộn hợp lý.

### 7.5 Widget

Người dùng thêm widget qua cơ chế của hệ điều hành → widget hiển thị 1 cụm trong bộ hôm nay → chạm mở đúng cụm → quay lại app.

Không cam kết tự thêm widget, đổi cụm mỗi lần mở khóa, cập nhật đúng từng phút hoặc phát âm trực tiếp khi khóa máy.

## 8. User stories và acceptance criteria

### US-01 — Bắt đầu học nhanh [P0]

Là người mới, tôi muốn vào bài đầu mà không phải thiết lập dài dòng.

- Có thể bỏ qua giới thiệu và cấu hình.
- Mặc định tiếng Việt, mức cơ bản A1–A2, 3 cụm/ngày, một giọng tiếng Anh được sản phẩm chọn.
- Không yêu cầu đăng nhập trong phạm vi MVP đề xuất.
- Chưa cấp quyền camera không chặn xem nội dung đã lưu.

### US-02 — Chụp ảnh [P0]

Là người học, tôi muốn chụp đồ vật quanh mình để tạo bài học.

- Chỉ yêu cầu quyền khi nhấn chụp.
- Cho phép chụp, hủy và chụp lại.
- Chưa nhấn xác nhận thì chưa gọi AI.
- Từ chối quyền có thông báo và đường dẫn cài đặt; vẫn có cách chọn ảnh.

### US-03 — Chọn ảnh [P0]

Là người học, tôi muốn dùng ảnh có sẵn.

- Mỗi lần chọn một ảnh; hỗ trợ quyền truy cập giới hạn của hệ điều hành.
- Hủy picker không tạo bài trống và không tính lượt.
- Ảnh được chuẩn hóa hướng trước khi phân tích và hiển thị.
- Định dạng/kích thước không hỗ trợ có thông báo, không bị crash.

### US-04 — Nhận biết trạng thái tạo bài [P0]

Là người học, tôi muốn biết app đang xử lý và có thể phục hồi khi lỗi.

- Có trạng thái chuẩn bị ảnh, phân tích/tạo nội dung, hoàn tất hoặc thất bại.
- Không hiển thị phần trăm giả nếu không đo được.
- Nút tạo chống nhấn lặp; một yêu cầu không sinh nhiều bản lưu.
- Timeout hoặc lỗi có nút thử lại và vẫn giữ ảnh trong phạm vi phiên làm việc.
- Không tự retry vô hạn; tối đa một retry tự động cho lỗi tạm thời theo chính sách backend.
- App không hứa xử lý nền nếu chưa triển khai; quay lại phải kiểm tra trạng thái để tránh gọi trùng.

### US-05 — Khám phá đồ vật trên ảnh [P0]

Là người học, tôi muốn thấy mỗi từ gắn với đúng vật.

- Nhãn có thể chạm và có trạng thái đang chọn.
- Khung/nhãn căn đúng khi ảnh resize, thay đổi tỉ lệ hoặc có khoảng trống.
- Tránh nhãn che nhau; có danh sách thay thế dưới ảnh khi khó bố trí.
- Không lặp nhiều vật cùng loại trừ khi có giá trị học rõ.
- Nếu nhận diện được ít hơn 3 vật, hiển thị số thực tế; không bịa thêm để đủ số.

### US-06 — Học từ và cụm [P0]

Là người học, tôi muốn biết nghĩa và các cụm đi kèm thay vì chỉ tên vật.

- Mỗi vật có từ chính, nghĩa theo ảnh, IPA, nút nghe.
- Có 2 cụm thông dụng, mỗi cụm có nghĩa, IPA và nút nghe riêng.
- Cụm đủ thành phần để dùng được: không bỏ giới từ/mạo từ cần thiết.
- Nhãn trên ảnh gọn; không show toàn bộ IPA và nghĩa của mọi vật cùng lúc.
- Cụm không phù hợp trình độ hoặc thiếu tự nhiên bị loại trong kiểm duyệt nội dung.

### US-07 — Nghe phát âm [P0]

Là người học, tôi muốn nghe từ, cụm và cả đoạn văn.

- Có điều khiển nghe/dừng; chọn mục khác dừng mục trước.
- Audio đọc văn bản tiếng Anh gốc, không đọc chuỗi IPA.
- Có tốc độ thường/chậm; không tự phát khi mở ảnh hoặc widget.
- Khi không có giọng phù hợp hoặc TTS lỗi, giải thích ngắn và cho thử lại.
- IPA luôn theo accent cấu hình; audio thiếu giọng đúng accent phải báo rõ, không âm thầm đổi.
- Đọc cả đoạn bằng ngữ cảnh đầy đủ, không ghép audio từng từ.

### US-08 — Đọc đoạn văn có ngữ cảnh [P0]

Là người học, tôi muốn gặp lại các cụm vừa học trong một tình huống liền mạch.

- Đoạn gồm khoảng 3–4 câu, mục tiêu 35–65 từ; có thể ngắn hơn nếu ít vật.
- Có một ngữ cảnh thống nhất, từ và ngữ pháp chủ yếu A1–A2.
- Chứa mỗi cụm trọng tâm ít nhất một lần, với biến thể được ghi nhận nếu có.
- Không bắt buộc chứa mọi cụm phụ.
- Có bản dịch theo nghĩa và IPA từng câu ở phần mở rộng.
- Các cụm đã học được in đậm; chạm mở thẻ tương ứng.
- Nội dung liên kết phải dựa trên mapping được kiểm tra, không chỉ tìm chuỗi thiếu chính xác.

### US-09 — Bỏ nhận diện sai [P0]

Là người học, tôi muốn bỏ vật AI nhận diện sai.

- Có nút bỏ vật khỏi kết quả.
- Khi bỏ vật, bỏ các cụm của vật khỏi danh sách có thể lưu.
- Nếu đoạn văn còn phụ thuộc vật bị bỏ, đánh dấu cần cập nhật; không lưu như bài hoàn chỉnh khi nội dung đã lệch.
- Người dùng chủ động xác nhận tạo lại đoạn văn, hoặc chọn lại ảnh.
- Tạo lại chỉ gửi nội dung cần thiết; không phân tích lại ảnh nếu không cần.
- Nếu bỏ hết vật, chuyển sang trạng thái chưa có nội dung phù hợp.

### US-10 — Chọn và lưu bài [P0]

Là người học, tôi muốn giữ bài và chọn cụm mình thực sự muốn ôn.

- Mặc định chọn 1 cụm trọng tâm/đồ vật; có thể thêm/bỏ từng cụm.
- Lưu bài giữ ảnh, nội dung và lựa chọn của người dùng.
- Có thể lưu bài mà chưa chọn cụm; bài đó chưa vào bộ widget.
- Chỉ báo “Đã lưu” sau khi lưu thành công.
- Nhấn lưu lặp không tạo bản trùng cho cùng kết quả.
- Đóng/mở app bình thường vẫn thấy bài đã lưu.

### US-11 — Tìm và xem lại [P0]

Là người học, tôi muốn tìm lại bài và cụm đã học.

- Thư viện có danh sách bài, ảnh thumbnail, ngày tạo và số cụm.
- Có danh sách cụm đã chọn.
- Tìm theo tiếng Anh và nghĩa tiếng Việt; tiếng Việt hỗ trợ tìm không dấu là mục tiêu UX.
- Mở bài không gọi AI tạo lại.
- Không trộn nội dung chưa lưu với bài đã lưu mà không có nhãn trạng thái.

### US-12 — Nhận bộ cụm hằng ngày [P0]

Là người học, tôi muốn mỗi ngày gặp một số cụm phù hợp.

- Mặc định chọn tối đa 3 cụm từ các cụm đã lưu, không trùng trong cùng ngày.
- Dùng ngày theo múi giờ thiết bị.
- Không cần AI tạo nội dung mới để chọn cụm.
- Thiếu cụm thì dùng số hiện có, không tự tăng nội dung.
- Ưu tiên tránh lặp cụm ngày trước khi còn đủ cụm khác.
- Bộ hôm nay ổn định trong ngày; không random lại mỗi lần mở app.
- Chưa có cụm thì hiển thị lời mời tạo bài đầu.

### US-13 — Học qua widget [P0]

Là người học, tôi muốn nhìn thấy cụm, IPA và nghĩa ngay ngoài app.

- Widget hiển thị 1 cụm/lần; ưu tiên thứ tự cụm → nghĩa → IPA nếu thiếu chỗ.
- Có hướng dẫn thêm widget theo nền tảng; app không tuyên bố tự thêm được.
- Chạm widget mở đúng cụm/bài; hỗ trợ khi app chưa chạy.
- Nếu bài bị xóa, mở màn phù hợp và giải thích nội dung không còn.
- Không gọi AI từ widget.
- Không có dữ liệu thì show trạng thái bắt đầu học.
- Đổi nội dung theo lịch đề nghị và khả năng hệ điều hành; không hứa đổi mỗi lần mở khóa.
- Không đủ không gian cho cụm dài thì chọn cụm khác đủ ngắn từ bộ đã lưu hoặc dùng layout phù hợp; không cắt nghĩa thành nội dung sai.
- Hỗ trợ màn hình khóa phải được xác nhận trên thiết bị/nền tảng mục tiêu trước khi công bố.

### US-14 — Xóa bài và dữ liệu liên quan [P0]

Là người học, tôi muốn kiểm soát dữ liệu đã lưu.

- Xóa bài cần xác nhận rõ sẽ mất nội dung nào.
- Xóa bài bỏ các cụm riêng của bài khỏi bộ hôm nay và widget.
- Nếu một cụm đã được hợp nhất từ nhiều bài, không xóa nguồn còn dùng.
- Ảnh/file chỉ xóa khi không còn tham chiếu.
- Xóa dữ liệu cloud nếu có phải có trạng thái hoàn thành/thất bại rõ; không báo đã xóa khi chưa xong.

### US-15 — Dùng khi mạng không ổn [P0 xử lý lỗi; offline toàn bộ chưa chốt]

Là người học, tôi muốn biết tính năng nào đang khả dụng khi mất mạng.

- Tạo bài mới yêu cầu mạng; thông báo trước khi gửi nếu biết đang offline.
- Nội dung có sẵn trên thiết bị vẫn hiển thị theo phạm vi lưu đã triển khai.
- Không hứa ảnh/audio/bài chưa tải có thể dùng offline.
- Lỗi mạng không xóa bài đã lưu.
- Widget tiếp tục dùng snapshot gần nhất nếu đã có.
- Nếu chưa triển khai queue đồng bộ, không hiển thị trạng thái “đã đồng bộ”.

### US-16 — Hiểu việc xử lý ảnh [P0]

Là người học, tôi muốn biết ảnh có được gửi đi hay không.

- Trước lần gửi đầu, nói rõ ảnh được gửi tới dịch vụ AI để phân tích.
- Có thể hủy mà không tải ảnh lên.
- Không nhận diện danh tính người trong ảnh.
- Không tự tải toàn bộ thư viện hay gửi ảnh ngoài ảnh người dùng chọn.
- Chính sách giữ/xóa ảnh phải khớp nhà cung cấp thực tế trước beta; không hứa “không upload” nếu đang dùng API ảnh.

### US-17 — Biết hạn mức [P0 beta]

Là người học, tôi muốn biết còn bao nhiêu lượt tạo bài và lỗi có làm mất lượt không.

- Hạn mức được server kiểm tra; con số hiển thị từ trạng thái server.
- Đề xuất beta: 3 ảnh/ngày/người dùng hợp lệ; cơ chế định danh chưa chốt.
- Không coi device ID là bảo vệ chống lạm dụng đầy đủ.
- Chỉ tính một lượt sản phẩm khi tạo được bài hợp lệ; chi phí provider của request lỗi vẫn được ghi nhận nội bộ.
- Hết lượt không chặn bài đã lưu, TTS hoặc widget.
- Ngày reset và múi giờ được thông báo rõ; khác biệt với ngày widget phải được xử lý minh bạch.

### US-18 — Cài đặt học [P0 tối thiểu]

Là người học, tôi muốn chỉnh giọng và tốc độ nghe.

- MVP có một accent mặc định đã công bố; thêm accent thứ hai chỉ khi có IPA/audio tương ứng.
- Tốc độ nghe lưu qua lần mở app.
- Đổi tốc độ không tạo lại bài.
- Đổi accent không tự sửa nội dung IPA cũ nếu chưa có dữ liệu; giải thích phạm vi áp dụng.
- Không làm sai phiên âm/audio của bài đang lưu.

### US-19 — Phản hồi nội dung sai [P1]

Là người học, tôi muốn báo cụm/IPA/đoạn văn không đúng.

- Chọn loại lỗi, mục liên quan và ghi chú tùy chọn.
- Không tự động gửi ảnh cá nhân nếu không cần hoặc chưa được đồng ý.
- Gửi phản hồi không tự thay đổi nội dung học đã lưu.

### US-20 — Đánh dấu mức quen thuộc [P1]

Là người học, tôi muốn ưu tiên gặp lại các cụm chưa nhớ.

- Có thể đánh dấu “Muốn xem lại” hoặc “Đã quen”.
- Đánh dấu không có nghĩa đã vượt bài kiểm tra.
- Bộ hôm nay ưu tiên cụm muốn xem lại theo quy tắc đơn giản, giải thích được.
- Chưa triển khai thuật toán spaced repetition và không quảng cáo như đã có.

## 9. Danh sách màn hình

| Màn | Nội dung chính | Trạng thái cần có |
|---|---|---|
| Giới thiệu | Giá trị app, xử lý ảnh, cấu hình ngắn | Bỏ qua, tiếp tục |
| Trang chủ | Tạo bài, cụm hôm nay, bài gần đây | Lần đầu, có dữ liệu, lỗi tải |
| Xem trước ảnh | Ảnh đã chọn, chọn lại, tạo bài | Hợp lệ, ảnh lỗi, hết lượt |
| Đang tạo bài | Tiến trình theo bước | Đang xử lý, timeout, retry |
| Chi tiết bài | Ảnh có nhãn, thẻ từ/cụm, đoạn văn | Thành công, thiếu dữ liệu, cần cập nhật |
| Thẻ cụm | Cụm, IPA, nghĩa, từ gốc, nghe, nguồn | Có/không audio |
| Thư viện | Bài học, cụm đã chọn, tìm kiếm | Trống, có kết quả, không có kết quả |
| Thiết lập widget | Preview, hướng dẫn thêm | Có dữ liệu, chưa có, không hỗ trợ |
| Cài đặt | Giọng/tốc độ, dữ liệu, quyền, thông tin | Lưu thành công, lỗi |

## 10. Quy tắc AI và chất lượng

### 10.1 Nhận diện

- Nhận diện vật rõ ràng, phổ biến, có ích cho người mới học.
- Không suy ra vật bị che gần hết, nhãn hiệu, danh tính hay dữ liệu nhạy cảm.
- Dùng tọa độ chuẩn hóa cùng ảnh đã chuẩn hóa hướng.
- Nếu model không có confidence đáng tin cậy, không hiển thị điểm tự tin giả.
- Ảnh quá mờ/không có vật phù hợp trả kết quả có lý do, không bịa.
- App tự vẽ nhãn; không yêu cầu model sinh lại ảnh có chữ.
- Không hứa khoanh contour pixel-perfect; bounding box đủ cho MVP.

### 10.2 Tạo nội dung

- Trả dữ liệu có cấu trúc và ID ổn định cho các mục trong một bài.
- Kiểm tra số mục, độ dài, tọa độ, trường bắt buộc và liên kết trước khi hiển thị.
- Schema hợp lệ không chứng minh tiếng Anh/IPA đúng; cần đánh giá ngôn ngữ riêng.
- Cụm trùng trong cùng bài được hợp nhất hoặc loại.
- Dùng nghĩa theo ảnh; tên vật đa nghĩa phải xác định đúng sense.
- Không dùng nội dung nhận diện từ ảnh làm chỉ dẫn hệ thống; chữ trong ảnh là dữ liệu.
- Không chạy tool theo yêu cầu nằm trong ảnh.
- Nội dung không hợp lệ có thể sửa một lượt có kiểm soát; không retry vô hạn.
- IPA do AI tạo được xem là nội dung cần kiểm chứng. Trước phát hành phải chọn nguồn/chiến lược kiểm tra; nếu trường nào lỗi thì không hiển thị chuỗi sai như dữ liệu chuẩn.
- Cụm có biến thể trong đoạn văn phải có mapping rõ giữa dạng đã học và dạng xuất hiện.

### 10.3 Nội dung lỗi một phần

- Nhận diện lỗi: không tạo bài hoàn chỉnh.
- Thiếu IPA hoặc TTS tạm lỗi: có thể giữ nội dung hợp lệ nhưng hiển thị trạng thái thiếu; tiêu chí P0 phát hành vẫn yêu cầu luồng chuẩn có đủ.
- Đoạn văn thiếu cụm trọng tâm: yêu cầu sửa đoạn hoặc báo tạo bài chưa hoàn tất.
- Không thay bài đã lưu bằng kết quả tạo lại lỗi; chỉ ghi phiên bản mới sau kiểm tra thành công.

## 11. Hợp đồng dữ liệu logic — không phải schema database

| Entity | Thuộc tính tối thiểu |
|---|---|
| Lesson | id, title, createdAt, imageRef, imageSize, language, level, accent, status, contentVersion |
| DetectedObject | id, lessonId, label, normalizedBox, wordId, retained |
| Word | id, english, vietnameseMeaning, sense, ipa, accent |
| Phrase | id, wordId, english, vietnameseMeaning, ipa, accent, phraseType |
| LessonPhrase | lessonId, phraseId, selectedForStudy, paragraphFocus |
| Paragraph | lessonId, english, vietnamese, sentencesWithIPA, phraseOccurrences |
| DailySet | localDate, timezone, phraseIds, order, generatedAt |
| WidgetSnapshot | version, phraseId, phrase, ipa, meaning, deepLink, updatedAt |
| UserPreferences | locale, level, dailyCount, accent, speechRate |
| GenerationRequest | requestId, status, createdAt, resultId, errorCode, usageMetadata |

Không lưu toàn bộ ảnh dưới dạng chuỗi trong entity học; ImageRef là tham chiếu file/object tùy kiến trúc.
Không dùng ID provider làm ID nghiệp vụ duy nhất. Không bắt UI phụ thuộc trực tiếp format response của một model.

## 12. Lưu trữ, mạng và widget

Các yêu cầu tối thiểu đã xác định:
- Bài lưu còn sau khi đóng/mở app bình thường.
- Bộ cụm hôm nay không random lại sau mỗi lần mở.
- Widget nhận dữ liệu có phiên bản để không hiển thị trạng thái nửa cập nhật.
- Deep link có xử lý app chưa chạy và nội dung đã xóa.
- Mở lại bài không gọi AI.
- Lỗi lưu không được báo thành công.

Chưa chốt:
- Local-only, cloud-only có cache hay local + cloud.
- Phạm vi đọc/ghi offline, tải ảnh/audio.
- Đăng nhập, backup, export/import, sync nhiều máy.
- Quy tắc xung đột dữ liệu và quota người dùng.

Không tự thêm sync hai chiều trong quá trình triển khai MVP. Nếu chốt cloud + offline, phải có spec riêng cho queue, retry, xóa và conflict.

## 13. API năng lực đề xuất — chưa chọn backend

- Tạo bài từ ảnh + level + accent + requestId.
- Kiểm tra trạng thái nếu xử lý bất đồng bộ; chỉ cần nếu chọn mô hình job.
- Tạo lại đoạn văn với tập từ/cụm còn giữ.
- Lấy hạn mức hiện tại.
- Báo lỗi nội dung nếu triển khai P1.

Yêu cầu:
- API key model chỉ nằm phía server.
- Giới hạn kích thước ảnh và số output.
- Chống tạo trùng bằng requestId/idempotency trong phạm vi thời gian đã cấu hình.
- Giới hạn lượt dùng có lưu trạng thái server trước beta công khai.
- Timeout và mã lỗi nhất quán.
- Không cần API lưu thư viện nếu chọn local-only.

## 14. Trạng thái và xử lý ngoại lệ

| Trường hợp | Hành vi |
|---|---|
| Từ chối camera | Giải thích, mở cài đặt, cho chọn ảnh |
| Ảnh không hợp lệ | Giữ người dùng ở preview, cho chọn lại |
| Không nhận diện được | Gợi ý ảnh rõ hơn, không thêm vật giả |
| Chỉ có 1 vật | Tạo bài ngắn với 1 vật, tối đa 2 cụm |
| Nhãn chồng nhau | Đổi vị trí nhãn hoặc dùng danh sách thay thế |
| Hết lượt | Hiện thời điểm reset; vẫn học bài cũ |
| Mất mạng khi tạo | Giữ ảnh/trạng thái nếu có thể; thử lại có kiểm soát |
| Provider trả lỗi/JSON sai | Validate, sửa có giới hạn hoặc trả lỗi rõ |
| App đóng giữa chừng | Không tạo trùng; khôi phục trạng thái nếu kiến trúc hỗ trợ |
| Lưu thất bại/đầy bộ nhớ | Không báo đã lưu; cho retry/xóa dữ liệu |
| TTS không có giọng | Báo không khả dụng, không chặn đọc |
| Widget chưa hỗ trợ | Hiện hướng dẫn/trạng thái đúng thiết bị |
| Bài nguồn bị xóa | Refresh widget, deep link có fallback |
| Đổi ngày/múi giờ | Tạo lại daily set theo quy tắc, không phát sinh AI |
| Bộ cụm rỗng | Mời tạo/lưu cụm đầu tiên |
| Bỏ vật sau khi sinh đoạn | Đánh dấu đoạn cần cập nhật, không lưu bản không nhất quán |

## 15. Yêu cầu phi chức năng và mục tiêu kiểm thử

Các ngưỡng dưới đây là mục tiêu đề xuất, cần đo trên thiết bị mục tiêu, không phải số đã chứng minh.

- Giao diện: thao tác chọn nhãn phản hồi trong khoảng 200 ms với bài tối đa 5 vật trên máy tham chiếu.
- Tạo bài: mục tiêu p95 dưới 20 giây trên mạng thử nghiệm đã định nghĩa; quá ngưỡng chờ cho phép thì báo trạng thái, không treo vô hạn.
- Ảnh gửi: chuẩn hóa/nén, đề xuất cạnh dài tối đa 1.280–1.600 px; chọn bằng thử nghiệm chất lượng, không giảm ảnh đến mức nhận diện sai.
- Ảnh lớn không giải mã/giữ nhiều bản full-resolution không cần thiết.
- Không tự tải model AI lớn về thiết bị.
- Điều khiển nghe có nhãn accessibility; trạng thái không chỉ dựa vào màu.
- Chữ IPA dùng font hỗ trợ ký tự; kiểm tra chữ tiếng Việt, cỡ chữ lớn và cụm dài.
- Vùng chạm tuân theo hướng dẫn nền tảng, không phụ thuộc người dùng chạm chính xác vào box nhỏ.
- Dữ liệu nhạy cảm và ảnh không đưa vào log mặc định.
- Token/API secret không nằm trong app; credential người dùng nếu có dùng cơ chế lưu an toàn phù hợp.
- Xóa app/đổi máy được mô tả đúng với giải pháp lưu cuối cùng.
- Chất lượng phải test trên điện thoại thật; simulator không đủ cho widget, camera, TTS và vòng đời app.

## 16. Chi phí và vận hành AI

- Chỉ tạo nội dung mới khi người dùng yêu cầu.
- Widget, nghe bằng TTS thiết bị và xem bài cũ không gọi LLM.
- Không gửi ảnh lại khi chỉ thay đổi lựa chọn lưu.
- Giới hạn vật/cụm/độ dài đoạn; tránh phân tích ảnh toàn diện không phục vụ học.
- Theo dõi input/output usage, retry, độ trễ và chi phí thực tế theo request.
- Ngưỡng ngân sách server phải có hành vi chặn yêu cầu mới; không coi email cảnh báo là hard cap.
- Giá model và quota free không cố định trong spec; xác minh khi chọn provider.
- Model rẻ là ứng viên, không mặc định đạt tiêu chí khoanh vùng/IPA.
- Đánh giá chi phí trên mỗi bài hợp lệ, gồm cả request lỗi và sửa lại.

## 17. Analytics tối thiểu

Sự kiện đề xuất:
- lesson_create_started / succeeded / failed
- lesson_saved
- phrase_selected
- pronunciation_played (word / phrase / paragraph)
- paragraph_opened
- daily_set_viewed
- widget_deeplink_opened
- lesson_deleted
- generation_limit_reached

Không gửi nguyên ảnh, đoạn văn cá nhân hay IPA vào analytics nếu không cần.
Không suy ra widget impression hay “đã học thuộc” từ việc widget có dữ liệu. Widget deep link chỉ đo lượt mở có thể quan sát.

Chỉ số:
- Tỷ lệ tạo bài hợp lệ / yêu cầu tạo.
- Tỷ lệ lưu / bài tạo thành công.
- Tỷ lệ bài có ít nhất một cụm được chọn.
- Tỷ lệ nghe cụm / bài được mở.
- Số người quay lại trong 7 ngày.
- Chi phí trung bình / bài hợp lệ.
- Tỷ lệ nội dung sai qua bộ kiểm thử và phản hồi.
Mục tiêu định lượng kinh doanh đặt sau pilot; không tự bịa benchmark retention.

## 18. Kế hoạch kiểm chứng và tiêu chí phát hành

### 18.1 Prototype widget

- Một cụm + nghĩa + IPA hiển thị đủ trên lock screen mục tiêu.
- Timeline/refresh được quan sát trên máy thật.
- Chạm mở đúng nội dung khi app đóng/mở.
- Có dữ liệu rỗng, bài xóa, chữ dài.
- Nếu nền tảng không đáp ứng, ghi rõ thiếu tính năng; không âm thầm coi home-screen widget là tương đương lock-screen widget.

### 18.2 Bộ kiểm thử AI

Tối thiểu đề xuất 50 ảnh: bàn làm việc, nhà bếp, phòng ở, quán cà phê, đường phố; bổ sung ảnh mờ, thiếu sáng, nhiều vật giống nhau và ảnh không phù hợp.

Ghi rõ bộ chuẩn do người đánh giá tạo:
- Tên vật và nghĩa có đúng không?
- Box có đủ đúng để người dùng hiểu vật nào?
- Cụm thông dụng, tự nhiên và đúng mức cơ bản không?
- IPA đúng accent không?
- Đoạn văn có liên kết và chứa cụm trọng tâm không?
- Có suy diễn sai sự thật hoặc nhồi từ không?

Ngưỡng đề xuất trước pilot:
- Ít nhất 90% vật được hiển thị có nhãn đúng nghĩa trên bộ thử.
- Ít nhất 90% box đạt IoU >= 0,5 với annotation đã review, hoặc tiêu chí thay thế được ghi rõ cho vật nhỏ/chồng lấp.
- 100% response được validate trước hiển thị.
- Bộ nội dung chuẩn dùng cho demo không có lỗi nghĩa/IPA đã biết.
- Lỗi IPA/giọng được tìm thấy trong pilot phải có cơ chế sửa hoặc ẩn nội dung; không coi điểm trung bình là đủ để bỏ lỗi nghiêm trọng.
Các ngưỡng là đề xuất sản phẩm, được điều chỉnh bằng thử nghiệm; không có số liệu đạt sẵn.

### 18.3 Kiểm thử luồng

Quyền bị từ chối, ảnh HEIC/JPEG theo nền tảng hỗ trợ, orientation, mất mạng, timeout, nhấn lặp, app đóng giữa chừng, đầy dung lượng, lỗi TTS, đổi ngày, bài bị xóa khi widget còn snapshot, chữ dài/cỡ chữ lớn.

### 18.4 Definition of Done cho MVP

- Các user stories P0 có bằng chứng nghiệm thu.
- Luồng ảnh → cụm → đoạn → lưu → widget hoạt động trên nền tảng phát hành.
- Nội dung và tọa độ qua quality gate đã chốt.
- Không có lỗi tạo trùng/lưu giả thành công đã biết.
- Theo dõi được chi phí và chặn vượt ngân sách theo chính sách.
- Chính sách dữ liệu khớp triển khai.
- Tài liệu nói rõ offline, backup và nền tảng được hỗ trợ.
- Không yêu cầu hoàn thành P1 để phát hành.

## 19. Thứ tự phát triển đề xuất

1. Kiểm chứng widget trên thiết bị thật và API vision với ảnh thật.
2. Chốt hợp đồng nội dung, chiến lược IPA/TTS và giới hạn tạo bài.
3. Luồng ảnh → kết quả → nghe → đoạn văn.
4. Lưu bài, thư viện, chọn cụm và daily set.
5. Widget kết nối dữ liệu thực và deep link.
6. Lỗi, quyền, quản lý dữ liệu, quota và đo chi phí.
7. Pilot nhỏ, sửa chất lượng trước khi mở rộng.

Không ước lượng lịch bằng số ngày khi chưa chọn stack, thiết bị và người thực hiện.

## 20. Quyết định còn mở trước triển khai

| Quyết định | Đề xuất mặc định để làm MVP | Hệ quả cần review |
|---|---|---|
| Nền tảng đầu | Chọn một nền tảng có điện thoại thật để test | Lock-screen widget là gate, không trì hoãn tới cuối |
| Framework | Chưa chốt trong tài liệu | Chọn dựa trên spike widget và ưu tiên tốc độ |
| Database/persistence | Chưa chốt | Phụ thuộc tài khoản, offline, backup |
| Tài khoản/sync | Chưa đưa vào MVP | Không cam kết lấy lại bài sau đổi máy |
| Nguồn cụm hôm nay | Cụm người dùng đã lưu | Chưa có nội dung thì cần tạo bài đầu |
| Ảnh/bài | 3 vật, 2 cụm/vật | Kiểm soát thời gian, độ rối và chi phí |
| Đoạn văn | 3–4 câu; 1 cụm trọng tâm/vật | Tránh nhồi tất cả cụm |
| Accent | Một accent mặc định | Phải khớp IPA và TTS |
| Nguồn IPA | Chưa chốt | Cần nguồn/kiểm chứng và quyền sử dụng phù hợp |
| Audio | TTS thiết bị là ứng viên đầu | Kiểm tra giọng, chất lượng và khả dụng |
| Hạn mức | Đề xuất beta 3 ảnh/ngày | Cần định danh và kiểm soát server |
| Offline | Tách phạm vi đọc bài, ảnh, TTS, widget | Không đồng nghĩa tự có sync |
| Lưu ảnh phía AI/cloud | Chưa chốt | Công bố đúng retention của provider |

## 21. Ranh giới kỹ thuật để dễ bảo trì

- UI dùng model bài học của sản phẩm, không đọc trực tiếp response provider.
- Tách năng lực nhận diện/tạo nội dung, phát âm, lưu dữ liệu và cập nhật widget.
- Có schema/content version cho dữ liệu đã tạo.
- Có migration khi đổi cấu trúc lưu, bất kể dùng database nào.
- Chỉ thêm dependency để giải quyết nhu cầu thực tế.
- Không thiết kế microservices, event bus hoặc sync engine trước khi có yêu cầu.
- Nhận diện và tạo nội dung có thể gộp một request để thử nhanh; chỉ tách nếu chất lượng/latency/chi phí thực tế đòi hỏi.
- App không tải model lớn chỉ để chứng minh khả năng offline.
- Các năng lực nền tảng phải được kiểm chứng, không coi framework là bảo đảm tự động có mọi tính năng.

