#!/usr/bin/env python3
"""App Store 크리에이티브 자산(제품 페이지 헤더 · 검색 결과) 생성: HTML → 헤드리스 Chrome.

사용법: python3 scripts/make_creative_assets.py [언어 ...]     (없으면 전부)

자리
  docs/screenshots/creative/<스토어 로케일>/header.png   3840x1646  제품 페이지 맨 위
  docs/screenshots/creative/<스토어 로케일>/search.png   3840x2560  검색 결과 (없으면 스크린샷이 대신 보인다)

⚠️ 안전 영역 밖은 기기에 따라 잘린다. 글은 **반드시** 안전 영역 안에 둔다(배경 · 기기 그림은 넘쳐도 된다).
   수치는 Apple 공식 PSD 템플릿에서 잰 값이다(https://developer.apple.com/app-store/asset-best-practices/).
   아이폰에서 헤더는 가운데만 남고, 검색 결과는 약 385pt 폭으로 줄어 보인다. 그래서 글이 크다.

⚠️ 가격 · 할인 · 주소(URL) · 수상 · 다른 플랫폼 이름은 넣지 않는다(Apple 가이드).
"""
import shutil, subprocess, sys, pathlib, tempfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
RAW = ROOT / "docs" / "screenshots" / "raw" / "creative"
OUT = ROOT / "docs" / "screenshots" / "creative"
ICON = ROOT / "FamilyCourt" / "Assets.xcassets" / "AppIcon.appiconset" / "AppIcon.png"
CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"

# 앱 언어 코드 → App Store Connect 로케일 (make_marketing_screenshots.py 와 같다)
STORE = {"ko": "ko", "en": "en-US", "en-GB": "en-GB", "ja": "ja", "zh-Hans": "zh-Hans", "zh-Hant": "zh-Hant", "ru": "ru", "es": "es-ES", "de": "de-DE", "fr": "fr-FR", "it": "it", "pt-BR": "pt-BR", "th": "th", "vi": "vi", "cs": "cs", "da": "da", "el": "el", "fi": "fi", "id": "id", "nb": "nb", "nl": "nl-NL", "pl": "pl", "sv": "sv", "tr": "tr", "ar": "ar"}

# (가로, 세로, 안전 영역 left, top, right, bottom)
SPEC = {
    "header": (3840, 1646, (1097, 493, 2743, 1154)),
    "search": (3840, 2560, (836, 765, 3004, 1795)),
}

# 눈썹글 · 헤드라인 · 보조 문장은 검색 결과에 쓴다. 기기 화면(홈: 억울함 호소하기 · 법 위반 신고하기)과 같은 이야기다.
# 눈썹글은 검색어(가정법원 · 우리집법원)다. 스토어 이름은 '억울해요'.
SEARCH = {
    "ko": ("우리 집 가정법원", "억울하면<br>재판을 열어요", "판사도 변호인도<br>우리 가족이 직접 맡아요"),
    "en": ("Family Court", "Feeling wronged?<br>Open court", "Your family plays<br>judge and counsel"),
    "en-GB": ("Family Court", "Feeling wronged?<br>Open court", "Your family plays<br>judge and counsel"),
    "ja": ("ファミリーコート", "「ずるい！」は<br>裁判で解決", "裁判官も弁護人も<br>家族みんなで演じよう"),
    "zh-Hans": ("家庭法庭", "觉得委屈？<br>开庭解决", "法官和辩护人<br>全家一起来演"),
    "zh-Hant": ("家庭法庭", "覺得委屈？<br>開庭解決", "法官和辯護人<br>全家一起來演"),
    "ru": ("Семейный суд", "Обидно?<br>Открывайте суд", "Судью и защитника<br>играет ваша семья"),
    "es": ("Tribunal Familiar", "¿Algo injusto?<br>Abrid sesión", "Vuestra familia hace de<br>juez y abogado"),
    "de": ("Familiengericht", "Ungerecht?<br>Ab vor Gericht!", "Eure Familie spielt<br>Richter und Verteidiger"),
    "fr": ("Tribunal Familial", "Une injustice ?<br>Ouvrez l’audience", "Votre famille joue<br>juge et avocat"),
    "it": ("Tribunale di Famiglia", "Un torto?<br>Aprite l’udienza", "La famiglia fa<br>giudice e difensore"),
    "pt-BR": ("Tribunal da Família", "Sentiu injustiça?<br>Abra o tribunal", "Sua família faz de<br>juiz e defensor"),
    "th": ("ศาลครอบครัว", "รู้สึกไม่ยุติธรรม<br>เปิดศาลกันเลย", "ทั้งบ้านเป็นผู้พิพากษา<br>และทนายความ"),
    "vi": ("Tòa Án Gia Đình", "Thấy bất công?<br>Mở phiên tòa", "Cả nhà làm thẩm phán<br>và luật sư"),
    "cs": ("Rodinný soud", "Křivda?<br>Zahajte jednání", "Rodina hraje<br>soudce a obhájce"),
    "da": ("Familieretten", "Uretfærdigt?<br>Åbn retten", "Familien spiller<br>dommer og forsvarer"),
    "el": ("Οικογενειακό Δικαστήριο", "Κάτι άδικο;<br>Στο δικαστήριο!", "Η οικογένεια παίζει<br>δικαστή και συνήγορο"),
    "fi": ("Perhetuomioistuin", "Epäreilua?<br>Avaa istunto", "Perhe toimii<br>tuomarina ja avustajana"),
    "id": ("Pengadilan Keluarga", "Merasa tidak adil?<br>Buka sidang", "Keluarga jadi<br>hakim dan pembela"),
    "nb": ("Familieretten", "Noe urettferdig?<br>Åpne retten", "Familien spiller<br>dommer og forsvarer"),
    "nl": ("Familierechtbank", "Iets oneerlijk?<br>Open de zitting", "Het gezin speelt<br>rechter en raadsman"),
    "pl": ("Sąd Rodzinny", "Niesprawiedliwie?<br>Do sądu!", "Rodzina gra<br>sędziego i obrońcę"),
    "sv": ("Familjerätten", "Något orättvist?<br>Öppna rätten", "Familjen spelar<br>domare och försvarare"),
    "tr": ("Aile Mahkemesi", "Haksızlık mı var?<br>Duruşmayı açın", "Aile hakim ve<br>avukat olur"),
    "ar": ("محكمة العائلة", "تشعر بالظلم؟<br>افتح المحكمة", "القاضي والمحامي<br>من أهل البيت"),
}

# 헤더는 한 가지 약속: 다툼을 가족 역할극 재판으로 공정하게 푼다.
HEADER = {
    "ko": ("아이와 함께하는 가족 법원", "다투지 말고<br>재판으로 풀어요"),
    "en": ("A family court for kids", "Settle it with<br>a trial, not a fight"),
    "en-GB": ("A family court for children", "Settle it with<br>a trial, not a row"),
    "ja": ("子どものための家族裁判所", "けんかしないで<br>裁判で解決しよう"),
    "zh-Hans": ("陪孩子一起玩的家庭法庭", "别吵架<br>开庭来解决"),
    "zh-Hant": ("陪孩子一起玩的家庭法庭", "別吵架<br>開庭來解決"),
    "ru": ("Семейный суд для детей", "Не ссоримся —<br>решаем судом"),
    "es": ("Un tribunal familiar para niños", "Resolvedlo con<br>un juicio, no con una pelea"),
    "de": ("Ein Familiengericht für Kinder", "Klärt es vor Gericht,<br>nicht im Streit"),
    "fr": ("Un tribunal familial pour enfants", "Réglez ça par un procès,<br>pas par une dispute"),
    "it": ("Un tribunale di famiglia per bambini", "Risolvetelo con un processo,<br>non con una lite"),
    "pt-BR": ("Um tribunal da família para crianças", "Resolva em julgamento,<br>não em briga"),
    "th": ("ศาลครอบครัวสำหรับเด็ก ๆ", "ไม่ต้องทะเลาะ<br>ให้ศาลตัดสิน"),
    "vi": ("Tòa án gia đình cho trẻ em", "Đừng cãi nhau,<br>hãy để tòa xử"),
    "cs": ("Rodinný soud pro děti", "Řešte to soudem,<br>ne hádkou"),
    "da": ("En familieret for børn", "Løs det i retten,<br>ikke med skænderi"),
    "el": ("Ένα οικογενειακό δικαστήριο για παιδιά", "Λύστε το με δίκη,<br>όχι με καβγά"),
    "fi": ("Perhetuomioistuin lapsille", "Ratkaise oikeudessa,<br>älä riitelemällä"),
    "id": ("Pengadilan keluarga untuk anak", "Selesaikan lewat sidang,<br>bukan bertengkar"),
    "nb": ("En familierett for barn", "Løs det i retten,<br>ikke med krangel"),
    "nl": ("Een familierechtbank voor kinderen", "Los het op met een proces,<br>niet met ruzie"),
    "pl": ("Sąd rodzinny dla dzieci", "Rozwiążcie to procesem,<br>nie kłótnią"),
    "sv": ("En familjerätt för barn", "Lös det i rätten,<br>inte med bråk"),
    "tr": ("Çocuklar için aile mahkemesi", "Kavga etmeyin,<br>dava ile çözün"),
    "ar": ("محكمة عائلية للأطفال", "لا للشجار<br>نحلّها بمحاكمة"),
}

# ⚠️ 바탕 · 글자색은 앱 아이콘(크림빛 바탕의 나무 망치)과 AccentColor(#8A4A10 나무색) 에서 왔다.
#    아이와 쓰는 앱이라 밝고 따뜻하게. 글자는 망치 나무색의 짙은 갈색.
BASE_CSS = """
* { margin:0; padding:0; box-sizing:border-box; }
html,body { width:%(W)dpx; height:%(H)dpx; overflow:hidden; }
body { background:linear-gradient(160deg,#FFF6E4 0%%,#FDE7BC 60%%,#F8D48E 100%%); position:relative;
  font-family:-apple-system, "SF Pro Rounded", "Apple SD Gothic Neo", sans-serif; }
/* 헤드리스 Chrome 이 -apple-system 을 못 찾으면 Apple SD Gothic Neo 로 떨어져 그리스어·폴란드어 글자가 깨진다 */
body:not(:lang(ko)) { font-family:system-ui, "Helvetica Neue", sans-serif; }
body:lang(ja) { font-family:"Hiragino Sans", system-ui, sans-serif; }
body:lang(zh-Hans) { font-family:"PingFang SC", system-ui, sans-serif; }
body:lang(zh-Hant) { font-family:"PingFang TC", system-ui, sans-serif; }
.glow { position:absolute; border-radius:50%%; filter:blur(160px); pointer-events:none; }
.text { position:absolute; display:flex; flex-direction:column; justify-content:center; }
.eyebrow { font-weight:800; color:#8A4A10; letter-spacing:-0.01em; line-height:1.15; }
.headline { font-weight:900; color:#4A2C12; letter-spacing:-0.03em; line-height:1.12; text-wrap:balance; }
.sub { font-weight:600; color:#8A6440; letter-spacing:-0.01em; line-height:1.35; text-wrap:balance; }
/* 한국어는 낱말 중간에서 끊지 않는다. */
:lang(ko) .headline, :lang(ko) .sub, :lang(ko) .eyebrow { word-break:keep-all; }
/* 아랍어는 글자 사이를 좁히지 않는다(낱말이 붙는다). */
:lang(ar) .headline, :lang(ar) .sub, :lang(ar) .eyebrow { letter-spacing:0; }
.phone { position:absolute; background:#2a1d12; border:6px solid #6b4a2c; padding:40px; border-radius:190px;
  box-shadow: 0 60px 140px rgba(120,70,10,.35); }
.phone img { width:100%%; display:block; border-radius:152px; }
.mascot { position:absolute; border-radius:22%%; box-shadow:0 40px 100px rgba(150,90,10,.30); }
.spark { position:absolute; color:#fff; opacity:.9; }
"""

# 글이 상자를 넘지 않을 때까지 줄인다. 잘리는 글은 없다 - 끝까지 안 맞으면 표시하고 멈춘다.
FIT_JS = """
<script>
// 문구에 적은 줄(<br>)보다 더 쪼개지면 "Rispondi / con un / tocco" 처럼 읽기가 끊긴다.
// 적은 줄 수를 지킬 때까지 줄인다.
function lines(el) {
  return Math.round(el.getBoundingClientRect().height / parseFloat(getComputedStyle(el).lineHeight));
}
function fit(box, el, max, min) {
  const want = el.querySelectorAll('br').length + 1;
  let size = max;
  el.style.fontSize = size + 'px';
  while (size > min && (box.scrollHeight > box.clientHeight + 1 || box.scrollWidth > box.clientWidth + 1 ||
         lines(el) > want)) {
    size -= 4; el.style.fontSize = size + 'px';
  }
  if (box.scrollHeight > box.clientHeight + 1 || box.scrollWidth > box.clientWidth + 1 || lines(el) > want)
    document.body.dataset.overflow = '1';
}
document.fonts.ready.then(() => {
  const box = document.querySelector('.text');
  const h = document.querySelector('.headline');
  fit(box, h, +h.dataset.max, +h.dataset.min);
  document.body.dataset.done = '1';
});
</script>
"""


def phone(img, left, top, width, rotate=0):
    return (f'<div class="phone" style="left:{left}px;top:{top}px;width:{width}px;'
            f'transform:rotate({rotate}deg)"><img src="{img}"></div>')


def search_html(lang):
    W, H, (l, t, r, b) = SPEC["search"]
    eyebrow, headline, sub = SEARCH[lang]
    sw, sh = r - l, b - t
    col = int(sw * 0.56)
    # 기기는 안전 영역 오른쪽 몫에 서서, 위아래로 넘쳐 화면 밖까지 이어진다(기기 그림은 잘려도 된다).
    ph_w = 1040
    ph_left = l + col + int(sw * 0.04)
    text_left = l
    if lang == "ar":   # 오른쪽에서 왼쪽: 글은 안전 영역 오른쪽, 기기는 왼쪽(거울 배치)
        ph_left = l + r - ph_left - ph_w
        text_left = r - col
    img = (RAW / lang / "01-home.png").as_uri()
    return f"""
<div class="glow" style="left:{ph_left - 300}px;top:500px;width:1700px;height:1700px;background:rgba(255,255,255,.55)"></div>
{phone(img, ph_left, t - 360, ph_w, 0)}
<div class="text" style="left:{text_left}px;top:{t}px;width:{col}px;height:{sh}px">
  <div class="eyebrow" style="font-size:96px">{eyebrow}</div>
  <div class="headline" data-max="250" data-min="140" style="margin-top:36px">{headline}</div>
  <div class="sub" style="font-size:84px;margin-top:52px">{sub}</div>
</div>"""


def header_html(lang):
    W, H, (l, t, r, b) = SPEC["header"]
    eyebrow, headline = HEADER[lang]
    sw, sh = r - l, b - t
    icon = ICON.as_uri()
    left_img = (RAW / lang / "02-verdict.png").as_uri()
    right_img = (RAW / lang / "01-home.png").as_uri()
    # 아이콘의 반짝이를 안전 영역 바깥에 흩는다. 아이폰에서는 잘려도 되는 장식이다.
    sparks = [(120, 140, 150), (1000, 1330, 110), (2780, 110, 120), (3660, 1250, 150), (3600, 300, 90)]
    sparks_html = "".join(f'<div class="spark" style="left:{x}px;top:{y}px;font-size:{z}px">✦</div>'
                          for x, y, z in sparks)
    return f"""
<div class="glow" style="left:{l - 200}px;top:{t - 400}px;width:{sw + 400}px;height:{sh + 800}px;background:rgba(255,255,255,.6)"></div>
{sparks_html}
{phone(left_img, 300, 360, 640, -9)}
{phone(right_img, 2900, 360, 640, 9)}
<img class="mascot" src="{icon}" style="left:{(W - 300) // 2}px;top:130px;width:300px">
<div class="text" style="left:{l}px;top:{t}px;width:{sw}px;height:{sh}px;align-items:center;text-align:center">
  <div class="eyebrow" style="font-size:76px">{eyebrow}</div>
  <div class="headline" data-max="210" data-min="110" style="margin-top:22px">{headline}</div>
</div>"""


def html_lang(lang):
    return {"zh-Hans": "zh-Hans", "zh-Hant": "zh-Hant"}.get(lang, lang)


def render(lang, kind):
    W, H, _ = SPEC[kind]
    body = search_html(lang) if kind == "search" else header_html(lang)
    rtl = ' dir="rtl"' if lang == "ar" else ""
    page = (f'<!doctype html><html lang="{html_lang(lang)}"{rtl}><head><meta charset="utf-8"><style>'
            f'{BASE_CSS % {"W": W, "H": H}}</style></head><body>{body}{FIT_JS}</body></html>')
    html_path = pathlib.Path(tempfile.gettempdir()) / f"familycourt-creative-{lang}-{kind}.html"
    html_path.write_text(page, encoding="utf-8")
    # 글이 끝까지 안 맞으면 그림을 만들지 않는다(잘린 글이 스토어에 올라가는 것보다 낫다).
    dom = subprocess.run([CHROME, "--headless=new", "--dump-dom", f"--window-size={W},{H}",
                          "--force-device-scale-factor=1", "--disable-gpu", "--virtual-time-budget=3000",
                          html_path.as_uri()], capture_output=True, text=True, timeout=90).stdout
    if 'data-done="1"' not in dom:
        raise SystemExit(f"글 맞추기가 끝나지 않았다: {lang} {kind}")
    if 'data-overflow="1"' in dom:
        raise SystemExit(f"글이 안전 영역을 넘는다: {lang} {kind} - 문구를 줄일 것")
    out_dir = OUT / STORE.get(lang, lang)
    out_dir.mkdir(parents=True, exist_ok=True)
    out_png = out_dir / f"{kind}.png"
    # ⚠️ Chrome 은 가끔 아무것도 안 그리고 끝나거나 멈춘다. 세 번까지 한다.
    for _ in range(3):
        try:
            r = subprocess.run([CHROME, "--headless=new", f"--screenshot={out_png}",
                                f"--window-size={W},{H}", "--force-device-scale-factor=1",
                                "--hide-scrollbars", "--disable-gpu", "--virtual-time-budget=3000",
                                "--allow-file-access-from-files", html_path.as_uri()],
                               capture_output=True, timeout=90)
        except subprocess.TimeoutExpired:
            continue
        if r.returncode == 0:
            break
    else:
        raise SystemExit(f"Chrome 이 그리지 못했다: {out_png}")
    print(f"rendered {out_png}")


if __name__ == "__main__":
    langs = sys.argv[1:] or list(SEARCH)
    for lang in langs:
        if lang not in SEARCH:
            raise SystemExit(f"모르는 언어: {lang} (아는 것: {', '.join(SEARCH)})")
        for kind in ("header", "search"):
            render(lang, kind)
