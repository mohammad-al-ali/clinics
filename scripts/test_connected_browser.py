"""Run against disposable local MySQL/API with the built Flutter web client.

All account/patient values are synthetic. Never target an existing pilot server.
No request bodies, session cookies, or credentials are recorded as artifacts.
"""
from pathlib import Path
from time import monotonic, sleep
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


def semantics(page):
    # Flutter's opt-in screen-reader layer exposes the same UI to locators.
    page.locator("flt-semantics-placeholder").evaluate("element => element.click()")


def run(browser):
    context = browser.new_context(viewport={"width": 390, "height": 844}, locale="ar-SY")
    page = context.new_page()
    page.set_default_timeout(30000)
    page.goto(ORIGIN)
    semantics(page)
    expect(page.get_by_role("button", name="إنشاء حساب", exact=True)).to_be_visible()
    page.get_by_role("button", name="إنشاء حساب", exact=True).click()
    email = f"browser-{uuid4().hex}@example.test"
    password = "Synthetic-browser-only-123!"
    page.get_by_role("textbox", name="البريد الإلكتروني").fill(email)
    page.get_by_role("textbox", name="كلمة المرور").fill(password)
    page.get_by_role("textbox", name="اسم العيادة").fill("عيادة اختبار")
    page.get_by_role("button", name="إنشاء الحساب", exact=True).click()
    expect(page.get_by_text("تم إنشاء الحساب. سجّل الدخول للمتابعة.", exact=True)).to_be_visible()
    login_password = page.get_by_role("textbox", name="كلمة المرور")
    login_password.click()
    page.keyboard.type(password)
    # Exercise the same edit/submit path a physical keyboard uses. Direct DOM
    # fill can leave Flutter's reused obscured controller empty after signup.
    page.keyboard.press("Enter")
    expect(page.get_by_role("button", name="موعد جديد", exact=True)).to_be_visible()
    page.get_by_role("button", name="موعد جديد", exact=True).click()
    page.get_by_role("textbox", name="اسم المريض").fill("مريض اختبار متصفح")
    page.get_by_role("textbox", name="رقم الهاتف").fill("000-000-0909")
    page.get_by_role("button", name="حدد وقت الوصول", exact=True).click()
    # Accept the displayed default arrival; no duration is introduced.
    page.get_by_role("button", name="حسنًا", exact=True).click()
    page.get_by_role("button", name="مراجعة الموعد", exact=True).click()
    page.get_by_role("button", name="حفظ الموعد", exact=True).click()
    page.get_by_text("مريض اختبار متصفح", exact=True).click()
    page.get_by_role("button", name="تعديل بيانات المريض", exact=True).click()
    page.get_by_role("textbox", name="اسم المريض").fill("مريض اختبار معدّل")
    page.get_by_role("button", name="حفظ التعديل", exact=True).click()
    expect(page.get_by_text("مريض اختبار معدّل", exact=True)).to_be_visible()
    page.screenshot(path=str(ARTIFACTS / "patient-edited.png"))
    # Reload proves that this is persisted and that the cookie restores the session.
    page.reload()
    semantics(page)
    expect(page.get_by_text("مريض اختبار معدّل", exact=True)).to_be_visible()
    page.get_by_role("button", name="بحث عن مريض", exact=True).click()
    page.get_by_role("textbox", name="اسم المريض أو رقم الهاتف").fill("000-000-0909")
    expect(page.get_by_text("مريض اختبار معدّل", exact=True)).to_be_visible()
    # A fresh load returns to Today; search itself does not alter persisted data.
    page.reload()
    semantics(page)
    page.get_by_role("button", name="تسجيل الخروج", exact=True).click()
    expect(page.get_by_role("button", name="دخول", exact=True)).to_be_visible()
    page.reload()
    semantics(page)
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
