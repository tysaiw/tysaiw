# 網路商店

給一間店用的電商網站：前台、後台、金流、版型編輯器都在同一個 Rails 專案裡。賣有規格的商品，也賣畫作。

- **商品**：上架、下架、排程上架；規格（尺寸、顏色…最多三層）各自有價格、貨號與庫存；批次操作與 CSV 匯出。
- **畫作**：原作只有一件，賣掉就顯示已售出；複製畫不限量；也可以不標價，讓客人先詢價，再寄出專屬的報價付款連結。作品頁會依實際尺寸畫出掛在牆上的樣子。
- **庫存**：下單先保留、付款才扣、逾期自動放回，每一次增減都有紀錄。
- **金流**：綠界、藍新、LINE Pay、銀行匯款。後台有逐步設定、連線測試、中文錯誤說明、收發紀錄；漏掉的付款通知會自動補查。
- **版型**：在後台拖拉區塊、改字型與配色，邊改邊預覽；有草稿、發布、版本還原。
- **數據**：GA4、Search Console、Meta 廣告的數字放在同一頁看，付款成功的訂單會回傳給 Meta。

## 在自己的電腦跑起來

需要 Ruby 3.4.13、PostgreSQL 16、libvips。

```bash
bin/setup --skip-server
bin/rails shop:owner EMAIL=you@example.com NAME=你的名字   # 印出後台密碼
PAYMENT_SIMULATOR=1 bin/dev
```

前台在 <http://localhost:3000>，後台在 <http://localhost:3000/admin>。第一次安裝會放進示範商品與訂單，店名、作品與圖片都是虛構的；不想要的話，第一行改成 `DEMO=0 bin/setup --skip-server`。

`PAYMENT_SIMULATOR=1` 會用本機的模擬頁面代替金流公司，不用申請帳號、不連外也能走完整個付款流程。先到後台「金流」把綠界的官方測試帳號填好，再到前台買一件。拿掉這個變數就會連到金流公司真正的測試站。

## 文件

- [上線](docs/上線.md)：主機、網域、寄信、備份、還原、更新
- [金流](docs/金流.md)：申請、測試、切到正式收款、收不到通知時怎麼查
- [數據](docs/數據.md)：連接 GA4、Search Console、Meta
- [資安](docs/資安.md)：做了哪些防護、哪些要你自己顧

## 程式放在哪裡

| 位置 | 內容 |
| --- | --- |
| `app/gateways` | 每一家金流一個類別，介面寫在 `gateways.rb` 開頭 |
| `app/services/orders`、`payments`、`inventory` | 建立訂單、套用付款結果、對帳、退款、庫存帳本 |
| `app/services/analytics` | Google、Meta 的讀取與回傳 |
| `app/models/theme_kit` | 版型有哪些區塊、每個區塊有哪些設定、內建版型 |
| `app/views/sections` | 每種區塊的畫面 |
| `app/controllers/storefront`、`admin` | 前台與後台 |
| `app/javascript` | Stimulus 控制器，不需要 Node 與打包 |
| `config/recurring.yml` | 排程：釋放逾期庫存、對帳、更新數據、清理 |
| `test/support/payment_simulator.rb` | 模擬金流，不會進正式環境的映像檔 |

庫存數量只能透過 `Inventory::Ledger` 改，付款結果只能透過 `Payments::Apply` 套用。這兩個地方負責鎖定順序與重複通知，不要繞過去直接改欄位。

**加一家金流**：在 `app/gateways/gateways` 寫一個類別，實作 `start`、`parse_notification`、`query`、`refund`、`check`，再放進 `Gateways::REGISTRY`。欄位、付款方式與設定步驟照 `ecpay.rb` 的寫法宣告，後台的設定畫面、結帳的付款選項與對帳就會自動出現。用表單跳轉的話，還要把對方的網域加進 `config/initializers/content_security_policy.rb`。

**加一種版型區塊**：在 `app/models/theme_kit/library.rb` 加一段宣告，再寫 `app/views/sections/_名稱.html.erb`。編輯器的表單與存檔檢查都由宣告產生。

安全政策不允許 `style=""` 與 `onclick=""`，樣式請寫進 CSS，互動請寫成 Stimulus 控制器。

## 檢查

```bash
bin/rails test   # 測試
bin/ci           # 測試、程式風格、程式碼弱點、套件漏洞，一次跑完
```
