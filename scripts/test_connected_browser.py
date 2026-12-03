"""Run against disposable local MySQL/API with the built Flutter web client.

All account/patient values are synthetic. Never target an existing pilot server.
No request bodies, session cookies, or credentials are recorded as artifacts.
"""
from pathlib import Path
from time import monotonic, sleep
from urllib.parse import parse_qs, urlparse
from urllib.request import urlopen
from uuid import uuid4

from playwright.sync_api import sync_playwright, expect

ORIGIN = "http://127.0.0.1:8080"
ARTIFACTS = Path("browser-checks")


def ready():
    deadline = monotonic() + 90
    while monotonic() < deadline:
        try:
            with urlopen(ORIGIN + "/", timeout=2) as response:
                if response.status == 200:
                    return
        except OSError:
            pass
        sleep(0.5)
    raise RuntimeError("Disposable backend/client did not become ready")


def semantics(page, ready_button):
    # The engine can replace its placeholder during startup. Ensure the final
    # page has actually exposed its Flutter accessibility tree after each load.
    button = page.get_by_role("button", name=ready_button, exact=True)
    deadline = monotonic() + 30
    while monotonic() < deadline:
        if button.is_visible():
            return
        page.evaluate("""() => {
            for (const placeholder of document.querySelectorAll('flt-semantics-placeholder')) {
                placeholder.click();
            }
        }""")
        sleep(0.25)
    expect(button).to_be_visible()


def enter_text(page, label, value):
    # Focus the rendered Flutter field first. The semantics DOM and the active
    # browser editor can be distinct elements, so do not fill the DOM proxy.
    page.get_by_role("textbox", name=label, exact=True).click()
    editor = page.locator("input:focus, textarea:focus")
    expect(editor).to_be_focused()
    page.keyboard.press("Control+a")
    page.keyboard.insert_text(value)
    if not editor.evaluate("(element, expected) => element.value === expected", value):
        raise AssertionError(f"The focused editor did not accept input for {label}")


def run(browser):
    context = browser.new_context(viewport={"width": 390, "height": 844}, locale="ar-SY")
    page = context.new_page()
    page.set_default_timeout(30000)
    page.goto(ORIGIN)
    semantics(page, "إنشاء حساب")
    expect(page.get_by_role("button", name="إنشاء حساب", exact=True)).to_be_visible()
    page.get_by_role("button", name="إنشاء حساب", exact=True).click()
    email = f"browser-{uuid4().hex}@example.test"
    password = "40719358"  # a synthetic eight-digit PIN (D61), used only against the test database
    enter_text(page, "رقم الهاتف أو البريد", email)
    enter_text(page, "رمز الدخول", password)
    enter_text(page, "اسمك", "طبيب اختبار")
    enter_text(page, "اسم العيادة", "عيادة اختبار")
    page.get_by_role("button", name="إنشاء الحساب", exact=True).click()
    expect(page.get_by_role("button", name="دخول", exact=True)).to_be_visible()
    # Verify the newly registered account can sign in on a fresh page too.
    page.reload()
    semantics(page, "دخول")
    enter_text(page, "رقم الهاتف أو البريد", email)
    enter_text(page, "رمز الدخول", password)
    page.keyboard.press("Enter")
    expect(page.get_by_role("button", name="موعد جديد", exact=True)).to_be_visible()
    page.get_by_role("button", name="موعد جديد", exact=True).click()
    enter_text(page, "اسم المريض", "مريض اختبار متصفح")
    enter_text(page, "رقم الهاتف", "000-000-0909")
    page.get_by_role("button", name="حدد وقت الوصول", exact=True).click()
    # Accept the displayed default arrival; no duration is introduced.
    page.get_by_role("button", name="حسنًا", exact=True).click()
    page.get_by_role("button", name="مراجعة الموعد", exact=True).click()
    page.get_by_role("button", name="حفظ الموعد", exact=True).click()
    expect(page.get_by_role("button", name="حفظ الموعد", exact=True)).to_be_hidden()
    # Flutter may merge the name, time and subtitle into one accessibility label.
    page.get_by_text("مريض اختبار متصفح").click()
    page.get_by_role("button", name="تعديل بيانات المريض", exact=True).click()
    # A quick booking leaves the record incomplete, so the full form also asks for sex and birth date.
    enter_text(page, "الاسم الكامل *", "مريض اختبار معدّل")
    page.get_by_role("radio", name="ذكر").or_(page.get_by_role("button", name="ذكر", exact=True)).first.click()
    enter_text(page, "تاريخ الميلاد *", "1/1/1980")
    page.get_by_role("button", name="حفظ التعديل", exact=True).click()
    expect(page.get_by_text("مريض اختبار معدّل")).to_be_visible()
    page.screenshot(path=str(ARTIFACTS / "patient-edited.png"))
    # Reload proves that this is persisted and that the cookie restores the session.
    page.reload()
    semantics(page, "موعد جديد")
    expect(page.get_by_text("مريض اختبار معدّل")).to_be_visible()
    # Header tooltips can expose off-screen accessibility proxies; activate
    # their semantic action rather than clicking the proxy's coordinates.
    page.get_by_role("button", name="بحث عن مريض", exact=True).evaluate("element => element.click()")
    phone = "000-000-0909"

    def is_phone_search(response):
        url = urlparse(response.url)
        return url.path == "/api/patients" and parse_qs(url.query).get("q") == [phone]

    with page.expect_response(is_phone_search) as search:
        enter_text(page, "اسم المريض أو رقم الهاتف", phone)
    result = search.value
    assert result.ok, f"Phone search failed with HTTP {result.status}"
    assert any(
        row["name"] == "مريض اختبار معدّل" and row["phone"] == phone
        for row in result.json()["items"]
    ), "Phone search did not return the edited patient"
    # A fresh load returns to Today; search itself does not alter persisted data.
    page.reload()
    semantics(page, "موعد جديد")
    # Sign-out lives in the المزيد tab and asks for confirmation.
    page.get_by_role("tab", name="المزيد").or_(page.get_by_role("button", name="المزيد")).first.click()
    page.get_by_role("button", name="تسجيل الخروج").evaluate("element => element.click()")
    page.get_by_role("button", name="خروج", exact=True).click()
    expect(page.get_by_role("button", name="دخول", exact=True)).to_be_visible()
    page.reload()
    semantics(page, "دخول")
    expect(page.get_by_role("button", name="دخول", exact=True)).to_be_visible()
    context.close()


if __name__ == "__main__":
    ARTIFACTS.mkdir(exist_ok=True)
    ready()
    with sync_playwright() as playwright:
        with playwright.chromium.launch() as browser:
            try:
                run(browser)
            except Exception:
                for context in browser.contexts:
                    for page in context.pages:
                        page.screenshot(path=str(ARTIFACTS / "failed.png"))
                raise
    print("PASS: real Flutter/browser registration, login, booking, patient edit/search, reload and logout")
