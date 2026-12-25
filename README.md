# 行きたい場所リスト（wish_place_map）

行きたい場所の名前と住所を登録すると、一覧と地図のピンで見られるミニアプリです。
Google Maps API との連携と、AWS EC2 への自分の手でのデプロイを経験するために、7日間で作りました。

**公開URL**：http://52.192.6.76
### 一覧と地図
![一覧と地図の画面](https://i.gyazo.com/bba3b279c7a2a03894110d956ba77fbf.jpg)

### 場所の登録
![場所の登録画面](https://i.gyazo.com/870b960cb55184cd071b584992faa2e6.png)


---

## 作った目的

- **外部APIを連携できるようになる**：Google Maps の2つのAPIを、サーバー側（Ruby）とブラウザ側（JavaScript）の両方から使う
- **AWSの仕組みを自分の言葉で説明できるようになる**：これまで使っていたRender（PaaS）では見えなかった「サーバーを用意する」「ネットに公開する」「Railsを動かし続ける」を、EC2で自分で設定する

## 機能

- 場所の名前と住所を登録する（住所から緯度・経度を自動で取得）
- 登録した場所を、一覧と地図のピンで表示する

機能は「登録」と「一覧＋地図」だけに絞り、7日間でデプロイまで終えることを優先しました。

---

## 使用技術と選んだ理由

| 項目 | 使ったもの | 選んだ理由 |
| --- | --- | --- |
| 言語・フレームワーク | Ruby 3.4 / Rails 8.1 | 学習中のため |
| データベース | SQLite | DBサーバーが不要で構成がシンプル。Rails 8は本番でもSQLiteを使える |
| JavaScript | Stimulus（importmap） | Rails 8標準。Node.jsなしで動かせる |
| デザイン | Pico CSS | HTMLを書くだけで整った見た目になる。機能とデプロイに時間を使うため |
| 住所 → 緯度経度 | Geocoding API | Rubyから外部APIを呼ぶ経験をするため |
| 地図の表示 | Maps JavaScript API | ブラウザで地図とピンを表示するため |
| サーバー | AWS EC2（Amazon Linux 2023、t3.micro） | 仕組みを理解して説明できるようにするため |
| Webサーバー | Nginx + Puma（systemd） | EC2でRailsを公開する定番の構成 |

---

## AWS構成図

```mermaid
flowchart LR
  User[ブラウザ]

  subgraph AWS["AWS（東京リージョン）"]
    subgraph EC2["EC2（Amazon Linux 2023）"]
      Nginx["Nginx<br/>80番で受付"]
      Puma["Puma<br/>systemdで常に起動"]
      Rails["Rails"]
      DB[("SQLite")]
      Nginx --> Puma --> Rails --> DB
    end
    EIP["Elastic IP<br/>（固定のIP）"]
    SG["セキュリティグループ<br/>80: 全員 / 22: 自分のIPだけ"]
  end

  subgraph Google["Google Maps Platform"]
    Geo["Geocoding API"]
    MapsJS["Maps JavaScript API"]
  end

  User -->|http| EIP --> Nginx
  Rails -->|住所 → 緯度経度| Geo
  User -->|地図とピンを表示| MapsJS
```

**リクエストの流れ**

1. ブラウザが Elastic IP の80番にアクセスする
2. Nginx（受付）が受け取り、EC2の中の3000番で待っている Puma に渡す
3. Puma が Rails を動かし、SQLite からデータを読んで HTML を返す
4. ブラウザが HTML の中のデータを使って、Maps JavaScript API で地図とピンを描く

---

## 外部APIの使い方（サーバー側とブラウザ側の違い）

Google Maps には **2か所からつながります**。

| | Geocoding API | Maps JavaScript API |
| --- | --- | --- |
| 呼ぶ場所 | **サーバー**（Rails） | **ブラウザ**（JavaScript） |
| タイミング | 場所を登録するとき | 一覧ページを開いたとき |
| やること | 住所を緯度・経度に変換して保存する | 保存した緯度・経度で地図にピンを立てる |
| 実装 | `app/services/geocoding_client.rb`（Ruby標準の `Net::HTTP`） | `app/javascript/controllers/map_controller.js`（Stimulus） |

### 流れ

```txt
【登録するとき：サーバー側】
フォームで送信 → PlacesController#create → Place のバリデーション
  → GeocodingClient.call(住所) → Geocoding API → JSON で緯度経度が返る
  → latitude / longitude に入れて保存
  （住所が見つからないときは「Address が見つかりませんでした」と表示して保存しない）

【一覧を開くとき：ブラウザ側】
Rails が @places を JSON にして data 属性に入れる
  → Stimulus が受け取る → Maps JavaScript API で地図を作り、ピンを立てる
```

### APIキーの管理

キーは**サーバー用とブラウザ用の2つに分け**、それぞれに制限をかけています。

| キー | 使う場所 | 制限 |
| --- | --- | --- |
| サーバー用 | Geocoding API | Geocoding APIだけ ／ EC2と開発用PCのIPアドレスからだけ |
| ブラウザ用 | Maps JavaScript API | Maps JavaScript APIだけ ／ 公開URLとlocalhostからだけ |

- ブラウザ用のキーは HTML に出るため誰でも見られます。だから「どのURLから使えるか」で制限しています
- キーは `rails credentials` に暗号化して保存し、GitHub には `master.key` を上げていません

---

## 苦労した点と解決方法

### 1. SSHがタイムアウトした（IPv6とIPv4）

- **症状**：`ssh: connect to host ... port 22: Operation timed out`
- **切り分け**：鍵が違うなら `Permission denied` になるはず → 入口（セキュリティグループ）を疑った
- **原因**：EC2を作るときに「マイIP」を選んだら、**IPv6**のアドレスが入っていた。Elastic IPへのSSHは**IPv4**なので、ルールに合わずに止められていた
- **解決**：IPv6のルールはIPv4に書き換えられないため、SSHのルールを削除して作り直し、IPv4のアドレスを設定した

### 2. Rubyのインストールで `No space left on device`

- **症状**：`rbenv install` が `BUILD FAILED`。ログの最後に `No space left on device`
- **切り分け**：`free -h` でスワップは効いている（メモリ不足ではない）→ `df -h / /tmp` で `/tmp` だけ使用率が高い
- **原因**：Amazon Linux 2023 の `/tmp` は**メモリ上の小さな領域（約450MB）**で、20GBのディスクとは別だった
- **解決**：`TMPDIR=~/tmp rbenv install 3.4.13` で、一時ファイルをディスク上に置いて組み立てた

### 3. Nginxが「ようこそページ」を返し、Railsに届かない（IPv6）

- **症状**：`curl -I http://localhost` が Nginx の初期ページを返す
- **切り分け**：`nginx -T` で設定の読み込み順を確認 → 設定は正しい。`curl -4`（IPv4に限定）にすると Rails のレスポンスが返った
- **原因**：`localhost` はIPv6（`::1`）でもつながる。初期ページの設定は IPv6 で待っていたのに、自分の設定は IPv4 の `listen 80` だけだった
- **解決**：`listen [::]:80;` を追加した

### 4. ブラウザで「このサイトにアクセスできません」

- **切り分け**：EC2から `curl` で公開URLにアクセスすると Rails まで届く → サーバー側は正常
- **原因**：Chrome が自動で `https://` に切り替えていた（443番は開けていない）
- **解決**：`http://` を明示して開いた

### 5. チャットにAPIキーが出てしまった

- **原因**：コンソールで確認していたとき、キーを含む行の結果がそのまま表示された
- **解決**：新しいキーを作って動作を確認してから、古いキーを削除した。以後はキーが表示される行の末尾に `; nil` を付け、`present?` で「読めたかどうか」だけ確認するようにした

### 学んだこと

トラブルは **内側（EC2の中から `curl localhost`）→ 外側（公開URL）→ ブラウザ** の順に、1つずつ切り分けると原因に早くたどり着けました。

---

## 今後やりたいこと

- 独自ドメインを取り、HTTPS化する
- 規模が大きくなったら、データベースを RDS の PostgreSQL に切り替える
- 場所の削除機能、ピンをクリックすると名前が出る機能
- Geocoding API の1日の上限回数を設定する

---

## ローカルでの起動方法

```bash
git clone https://github.com/toma-0105/wish_place_map.git
cd wish_place_map
bundle install
bin/rails db:prepare
bin/rails server
```

`config/credentials.yml.enc` に次の形で Google Maps の APIキーを登録する必要があります（`bin/rails credentials:edit`）。

```yaml
google_maps:
  browser_key: （Maps JavaScript API 用のキー）
  server_key: （Geocoding API 用のキー）
```
