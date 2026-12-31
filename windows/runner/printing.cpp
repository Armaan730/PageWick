#include "printing.h"

#include <commdlg.h>

namespace {

std::wstring Utf16FromUtf8(const std::string& text) {
  int length = static_cast<int>(text.size());
  std::wstring wide(length, L'\0');  // never longer than the UTF-8
  wide.resize(::MultiByteToWideChar(CP_UTF8, 0, text.data(), length,
                                    wide.data(), length));
  return wide;
}

// The usual printer's own settings, with the paper turned.
void TurnPaper(PRINTDLGEXW* dialog) {
  PRINTDLGEXW usual = *dialog;
  usual.Flags = PD_RETURNDEFAULT;
  usual.nPageRanges = usual.nMaxPageRanges = 0;
  usual.lpPageRanges = nullptr;
  // Without a printer the dialog says so itself.
  if (FAILED(::PrintDlgExW(&usual))) return;
  dialog->hDevMode = usual.hDevMode;
  dialog->hDevNames = usual.hDevNames;
  if (!usual.hDevMode) return;
  auto* settings = static_cast<DEVMODEW*>(::GlobalLock(usual.hDevMode));
  if (!settings) return;
  settings->dmFields |= DM_ORIENTATION;
  settings->dmOrientation = DMORIENT_LANDSCAPE;
  ::GlobalUnlock(usual.hDevMode);
}

}  // namespace

HRESULT StartPrint(HWND owner, const std::string& name, int pages,
                   int current_page, bool landscape, PrintStart* start) {
  PRINTPAGERANGE ranges[32] = {};
  PRINTDLGEXW dialog = {};
  dialog.lStructSize = sizeof(dialog);
  dialog.hwndOwner = owner;
  // The printer makes the copies: made here, the second copy of an odd
  // number of pages would begin on the back of the first.
  dialog.Flags =
      PD_RETURNDC | PD_USEDEVMODECOPIESANDCOLLATE | PD_NOSELECTION;
  dialog.nMaxPageRanges = ARRAYSIZE(ranges);
  dialog.lpPageRanges = ranges;
  dialog.nMinPage = 1;
  dialog.nMaxPage = pages;
  dialog.nCopies = 1;
  dialog.nStartPage = START_PAGE_GENERAL;
  if (landscape) TurnPaper(&dialog);

  HRESULT result = ::PrintDlgExW(&dialog);
  if (dialog.hDevMode) ::GlobalFree(dialog.hDevMode);
  if (dialog.hDevNames) ::GlobalFree(dialog.hDevNames);
  if (SUCCEEDED(result) && dialog.dwResultAction != PD_RESULT_PRINT) {
    result = S_FALSE;
  }
  if (result != S_OK) {
    if (dialog.hDC) ::DeleteDC(dialog.hDC);
    return result;
  }
  if (!dialog.hDC) return E_FAIL;

  if (dialog.Flags & PD_CURRENTPAGE) {
    start->ranges = {current_page, current_page};
  } else if (dialog.Flags & PD_PAGENUMS) {
    for (DWORD i = 0; i < dialog.nPageRanges; i++) {
      start->ranges.push_back(static_cast<int32_t>(ranges[i].nFromPage));
      start->ranges.push_back(static_cast<int32_t>(ranges[i].nToPage));
    }
  }

  std::wstring title = Utf16FromUtf8(name);
  DOCINFOW document = {sizeof(document)};
  document.lpszDocName = title.c_str();
  // "Microsoft Print to PDF" asks here where to put the file, over whichever
  // window is in front.
  ::SetForegroundWindow(owner);
  if (::StartDocW(dialog.hDC, &document) <= 0) {
    DWORD error = ::GetLastError();
    ::DeleteDC(dialog.hDC);
    bool cancelled =
        error == ERROR_CANCELLED || error == ERROR_PRINT_CANCELLED;
    return cancelled ? S_FALSE : E_FAIL;
  }
  start->printer = dialog.hDC;
  return S_OK;
}

bool EndPrint(HDC printer, bool finished) {
  bool sent = true;
  if (finished) {
    sent = ::EndDoc(printer) > 0;
  } else {
    ::AbortDoc(printer);
  }
  ::DeleteDC(printer);
  return sent;
}
