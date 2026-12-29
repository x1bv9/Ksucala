# Ksucala（スカラ）

Linuxベースで、**マウスを必要としないUI**を持つOS。
ウィンドウはタイル状に自動配置され、起動・移動・切り替え・終了まで
すべてキーボードで完結する。

## 設計

| 層 | 採用 | 理由 |
|---|---|---|
| ベース | Debian 13 (trixie) | 安定していて、live-buildで配布用ISOを作りやすい |
| ウィンドウ管理 | Sway（Wayland） | タイリングWM。ウィンドウを並べる操作自体が不要になる |
| ランチャー | fuzzel | 名前を数文字打ってEnterで起動 |
| ターミナル | foot | 軽量・高速 |
| ブラウザ | qutebrowser | リンクをキーで選べる、キーボード専用設計 |
| ファイル管理 | yazi | vimキーで操作できる |
| エディタ | Neovim | キーボード完結 |
| 日本語入力 | fcitx5 + Mozc | 半角/全角で切り替え |
| ステータスバー | Waybar | ワークスペース・時計・電池などを常時表示 |
| 通知 | mako | Super+Nでキーボードから消せる |

マウス不要を徹底するため、トレイアイコン（クリック前提）は置かず、
スクリーンショットも範囲選択ではなく全画面キーで完結させている。
カーソルはタイピング中に自動で消える。

画面の右下には**キーボードマップ**（`keyboard-map/keyboard_map.py`）が
常駐し、物理キーを押すと対応するキーが青く光る。ショートカットを
覚える補助と、入力確認用。Super+Ctrl+Kで表示/非表示を切り替えられる。
キー入力の読み取りには `input` グループへの所属が必要（install.shが設定）。

見た目はシンプルで実用性重視のダークテーマ。過度な装飾はしない。

## キーバインド

`docs/keybindings.txt` 参照。OS上では **Super + /** でいつでも開ける。

中心になるのはこの4つだけ覚えればいい:

- **Super + Enter** ターミナル
- **Super + D** アプリ起動
- **Super + H/J/K/L** ウィンドウ移動
- **Super + 1〜9** ワークスペース切り替え

## 試し方（既存のDebian/Ubuntuに入れる場合）

```sh
./install.sh   # パッケージ導入と設定配置（既存設定はバックアップ）
# ログアウトして、ログイン画面で Sway セッションを選ぶ
```

## 起動ISO（Phase 3）

Debian 13 (trixie) ベースのライブISO。UEFI/BIOS両対応（iso-hybrid）で、
USBメモリに書き込んで起動できる。インストーラはまだ入っていない（Phase 4）。
自分のPCで試す手順（仮想マシン／USB）は [docs/try-ksucala.md](docs/try-ksucala.md) を参照。

- ライブユーザー: `ksucala` / パスワード `ksucala`（sudo・inputグループ所属）
- 起動すると自動ログインしてSwayが立ち上がる（表示マネージャなし）
- ロケール ja_JP.UTF-8、タイムゾーン Asia/Tokyo、JISキーボード
- ファイル管理は、Debianにyaziが無いためISO内では **ranger** に置換
  （Super+E。プロジェクト側の設定はyaziのまま）

ISOの再ビルド:

```sh
sudo apt install live-build debootstrap xorriso isolinux syslinux-common \
  grub-pc-bin grub-efi-amd64-bin mtools dosfstools \
  debian-archive-keyring squashfs-tools
cd iso
sudo ./build.sh   # ../ksucala-amd64.hybrid.iso ができる
```

設定一式は `iso/config/`（パッケージリスト・hook・includes）にあり、
デスクトップ設定はビルド時にプロジェクトの `config/` から同期される。

QEMUでの起動確認:

```sh
cd iso
./boot-test.sh ~/workspace/your_files/Ksucala.iso ../docs 240
# docs/ksucala-boot.png（デスクトップ）と ksucala-boot-terminal.png が保存される
# KVMが無い環境ではエミュレーションが遅いので待ち時間を長めに取る
```

注意: コンテナ環境ではlive-buildのsysfs/bindマウントが拒否されることがある。
その場合はホスト側live-buildのマウント処理にbind mount/コピーの
フォールバックが必要（通常のDebian/Ubuntuホストでは不要）。

## ロードマップ

- [x] **Phase 1: キーボードUIプロトタイプ** — Sway設定一式＋実画面で確認
- [ ] **Phase 2: アプリ選定の確定** — ブラウザ/ファイル/エディタ/日本語入力を実機感覚で調整
- [x] **Phase 3: 起動可能ISO** — Debian 13 (trixie) live-buildでISOを作成し、
      QEMU (UEFI) でSwayデスクトップ＋キーボードマップ表示まで起動確認済み
- [ ] **Phase 4: インストーラと初期設定** — インストール直後から日本語・キーボードUIで使える状態に
- [ ] **Phase 5: 独自要素** — 起動画面、壁紙、設定ツール、名前の確定

## 前の自作カーネル版について

`~/workspace/MyOS/` のUEFIブートローダー（Phase 1）は学習用として残す。
実用OSとしてはこちら（Linuxベース）を本線にする。
