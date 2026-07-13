#include "stdafx.h"
#include "MachDevice.h"

//=====================================================================
// MistPulse: pulse M7/M9, timer OnMs/OffMs (milli giay) tu MistPulse.ini
//=====================================================================

VoidShort DoButton = NULL;
IntShort GetMenuRange = NULL;
DoubleShort GetDRO = NULL;
VoidShortDouble SetDRO = NULL;
BoolShort GetLED = NULL;
VoidShortBool SetLED = NULL;
VoidLPCSTR Code = NULL;
char *ProfileName = NULL;

static void *g_Engine = NULL;
static void *g_Setup = NULL;
static void *g_MainPlanner = NULL;
static void *g_MachView = NULL;

static bool g_TimerArmed = false;
static bool g_MistOn = false;
static DWORD g_PhaseStartMs = 0; // GetTickCount bat dau pha hien tai
static int  g_CycleCount = 0;
static bool g_LastWant = false;
static int  g_IdleLogTicks = 0;
static bool g_UpdateSeen = false;
static int  g_MenuBase = 0; // +0 Start, +1 Stop, +2 Settings
static int  g_OnMs = 1000;
static int  g_OffMs = 5000;
static int  g_IniReloadTicks = 0;

enum {
	IDC_LBL_ON = 2001,
	IDC_EDIT_ON = 2002,
	IDC_LBL_OFF = 2003,
	IDC_EDIT_OFF = 2004,
	IDC_BTN_SAVE = 2005,
	IDC_BTN_START = 2006,
	IDC_BTN_STOP = 2007,
	IDC_BTN_CLOSE = 2008,
	IDC_LBL_HINT = 2009
};

static void LogMsg(const char *fmt, ...);
static void ArmTimer(const char *reason);
static void DisarmTimer(const char *reason);
static void ApplyMist(bool on);

static int ClampMs(int v)
{
	if (v < 1)
		return 1;
	if (v > 3600000) // max 1 gio
		return 3600000;
	return v;
}

static void LoadIni()
{
	// Uu tien OnMs/OffMs; neu chua co thi doc OnSec/OffSec cu (giay -> ms)
	int on = GetPrivateProfileIntA("Timer", "OnMs", -1, MIST_INI_FILE);
	int off = GetPrivateProfileIntA("Timer", "OffMs", -1, MIST_INI_FILE);
	if (on < 0)
	{
		const int onSec = GetPrivateProfileIntA("Timer", "OnSec", 1, MIST_INI_FILE);
		on = onSec * 1000;
	}
	if (off < 0)
	{
		const int offSec = GetPrivateProfileIntA("Timer", "OffSec", 5, MIST_INI_FILE);
		off = offSec * 1000;
	}
	g_OnMs = ClampMs(on);
	g_OffMs = ClampMs(off);
}

static void SaveIni()
{
	char buf[32];
	sprintf_s(buf, "%d", g_OnMs);
	WritePrivateProfileStringA("Timer", "OnMs", buf, MIST_INI_FILE);
	sprintf_s(buf, "%d", g_OffMs);
	WritePrivateProfileStringA("Timer", "OffMs", buf, MIST_INI_FILE);
	// Xoa key giay cu neu con
	WritePrivateProfileStringA("Timer", "OnSec", NULL, MIST_INI_FILE);
	WritePrivateProfileStringA("Timer", "OffSec", NULL, MIST_INI_FILE);
	LogMsg("INI saved  OnMs=%d OffMs=%d  (%s)", g_OnMs, g_OffMs, MIST_INI_FILE);
}

static int PhaseLimitMs()
{
	return g_MistOn ? g_OnMs : g_OffMs;
}

static DWORD ElapsedMs(DWORD start)
{
	return GetTickCount() - start; // wrap-around OK voi unsigned
}

static void LogMsg(const char *fmt, ...)
{
	FILE *fp = NULL;
	if (fopen_s(&fp, MIST_LOG_FILE, "a") != 0 || !fp)
		return;

	SYSTEMTIME st;
	GetLocalTime(&st);
	fprintf(fp, "%04d-%02d-%02d %02d:%02d:%02d.%03d  ",
		st.wYear, st.wMonth, st.wDay,
		st.wHour, st.wMinute, st.wSecond, st.wMilliseconds);

	va_list args;
	va_start(args, fmt);
	vfprintf(fp, fmt, args);
	va_end(args);

	fputc('\n', fp);
	fclose(fp);
}

static bool ReadFlagFile(bool *existsOut)
{
	FILE *fp = NULL;
	if (fopen_s(&fp, MIST_FLAG_FILE, "r") != 0 || !fp)
	{
		if (existsOut)
			*existsOut = false;
		return false;
	}

	if (existsOut)
		*existsOut = true;

	char buf[32] = { 0 };
	const char *got = fgets(buf, (int)sizeof(buf), fp);
	fclose(fp);
	if (!got)
		return false;

	for (int i = 0; buf[i]; ++i)
	{
		if (buf[i] == '1')
			return true;
		if (buf[i] == '0')
			return false;
	}
	return false;
}

static void WriteTimerFlag(bool on)
{
	FILE *fp = NULL;
	if (fopen_s(&fp, MIST_FLAG_FILE, "w") != 0 || !fp)
	{
		LogMsg("ERROR khong ghi duoc flag %s", MIST_FLAG_FILE);
		return;
	}
	fputc(on ? '1' : '0', fp);
	fputc('\n', fp);
	fclose(fp);
}

static int ReadMistLed()
{
	if (!GetLED)
		return -1;
	return GetLED(OEM_LED_MIST) ? 1 : 0;
}

static void ApplyMist(bool on)
{
	g_MistOn = on;

	if (on)
		++g_CycleCount;

	if (Code)
	{
		if (on)
		{
			Code("M7");
			LogMsg("SEND M7  mist ON   duration=%dms  cycle=%d  led=%d",
				g_OnMs, g_CycleCount, ReadMistLed());
		}
		else
		{
			Code("M9");
			LogMsg("SEND M9  mist OFF  rest=%dms     cycle=%d  led=%d",
				g_OffMs, g_CycleCount, ReadMistLed());
		}
		g_PhaseStartMs = GetTickCount();
		return;
	}

	if (!DoButton)
	{
		LogMsg("ERROR ApplyMist: Code=NULL va DoButton=NULL");
		return;
	}

	DoButton(on ? OEM_MIST_ON : OEM_MIST_OFF);
	g_PhaseStartMs = GetTickCount();
	LogMsg("SEND DoButton %s  cycle=%d  led=%d",
		on ? "226(ON)" : "227(OFF)", g_CycleCount, ReadMistLed());
}

static void ArmTimer(const char *reason)
{
	g_TimerArmed = true;
	g_CycleCount = 0;
	g_LastWant = true;
	WriteTimerFlag(true);
	LogMsg("TIMER START (%s)  ON=%dms OFF=%dms", reason, g_OnMs, g_OffMs);
	ApplyMist(true);
}

static void DisarmTimer(const char *reason)
{
	const bool wasArmed = g_TimerArmed;
	g_TimerArmed = false;
	g_LastWant = false;
	WriteTimerFlag(false);
	ApplyMist(false);
	if (wasArmed)
		LogMsg("TIMER STOP (%s)  cycles=%d", reason, g_CycleCount);
	else
		LogMsg("TIMER STOP (%s)  (chua armed)", reason);
	g_CycleCount = 0;
}

static bool ReadEdits(HWND hDlg, int *onOut, int *offOut)
{
	char onBuf[32] = { 0 };
	char offBuf[32] = { 0 };
	GetWindowTextA(GetDlgItem(hDlg, IDC_EDIT_ON), onBuf, 31);
	GetWindowTextA(GetDlgItem(hDlg, IDC_EDIT_OFF), offBuf, 31);
	const int on = atoi(onBuf);
	const int off = atoi(offBuf);
	if (on < 1 || off < 1)
	{
		MessageBoxA(hDlg, "OnMs va OffMs phai >= 1 ms.", "MistPulse",
			MB_OK | MB_ICONWARNING);
		return false;
	}
	*onOut = ClampMs(on);
	*offOut = ClampMs(off);
	return true;
}

static LRESULT CALLBACK ConfigWndProc(HWND hWnd, UINT msg, WPARAM wParam, LPARAM lParam)
{
	switch (msg)
	{
	case WM_CREATE:
	{
		CreateWindowA("STATIC", "Mist ON (ms):", WS_CHILD | WS_VISIBLE,
			20, 20, 120, 20, hWnd, (HMENU)(INT_PTR)IDC_LBL_ON, NULL, NULL);
		CreateWindowA("EDIT", "", WS_CHILD | WS_VISIBLE | WS_BORDER | ES_NUMBER,
			160, 18, 80, 24, hWnd, (HMENU)(INT_PTR)IDC_EDIT_ON, NULL, NULL);

		CreateWindowA("STATIC", "Mist OFF / nghi (ms):", WS_CHILD | WS_VISIBLE,
			20, 55, 140, 20, hWnd, (HMENU)(INT_PTR)IDC_LBL_OFF, NULL, NULL);
		CreateWindowA("EDIT", "", WS_CHILD | WS_VISIBLE | WS_BORDER | ES_NUMBER,
			160, 53, 80, 24, hWnd, (HMENU)(INT_PTR)IDC_EDIT_OFF, NULL, NULL);

		CreateWindowA("BUTTON", "Luu", WS_CHILD | WS_VISIBLE,
			20, 100, 70, 28, hWnd, (HMENU)(INT_PTR)IDC_BTN_SAVE, NULL, NULL);
		CreateWindowA("BUTTON", "Bat timer", WS_CHILD | WS_VISIBLE,
			100, 100, 80, 28, hWnd, (HMENU)(INT_PTR)IDC_BTN_START, NULL, NULL);
		CreateWindowA("BUTTON", "Tat timer", WS_CHILD | WS_VISIBLE,
			190, 100, 80, 28, hWnd, (HMENU)(INT_PTR)IDC_BTN_STOP, NULL, NULL);
		CreateWindowA("BUTTON", "Dong", WS_CHILD | WS_VISIBLE,
			280, 100, 70, 28, hWnd, (HMENU)(INT_PTR)IDC_BTN_CLOSE, NULL, NULL);

		CreateWindowA("STATIC",
			"Don vi: milli giay. Vi du ON=1000, OFF=5000. Luu: C:\\Mach3\\MistPulse.ini",
			WS_CHILD | WS_VISIBLE,
			20, 145, 350, 35, hWnd, (HMENU)(INT_PTR)IDC_LBL_HINT, NULL, NULL);

		char buf[32];
		sprintf_s(buf, "%d", g_OnMs);
		SetWindowTextA(GetDlgItem(hWnd, IDC_EDIT_ON), buf);
		sprintf_s(buf, "%d", g_OffMs);
		SetWindowTextA(GetDlgItem(hWnd, IDC_EDIT_OFF), buf);
		return 0;
	}
	case WM_COMMAND:
		switch (LOWORD(wParam))
		{
		case IDC_BTN_SAVE:
		{
			int on = 0, off = 0;
			if (!ReadEdits(hWnd, &on, &off))
				return 0;
			g_OnMs = on;
			g_OffMs = off;
			g_PhaseStartMs = GetTickCount();
			SaveIni();
			MessageBoxA(hWnd, "Da luu timer (ms).", "MistPulse", MB_OK | MB_ICONINFORMATION);
			return 0;
		}
		case IDC_BTN_START:
		{
			int on = 0, off = 0;
			if (!ReadEdits(hWnd, &on, &off))
				return 0;
			g_OnMs = on;
			g_OffMs = off;
			SaveIni();
			ArmTimer("Config dialog");
			return 0;
		}
		case IDC_BTN_STOP:
			DisarmTimer("Config dialog");
			return 0;
		case IDC_BTN_CLOSE:
			DestroyWindow(hWnd);
			return 0;
		}
		break;
	case WM_CLOSE:
		DestroyWindow(hWnd);
		return 0;
	case WM_DESTROY:
		return 0;
	}
	return DefWindowProcA(hWnd, msg, wParam, lParam);
}

static void ShowConfigDialog()
{
	LoadIni();

	WNDCLASSA wc;
	ZeroMemory(&wc, sizeof(wc));
	wc.lpfnWndProc = ConfigWndProc;
	wc.hInstance = GetModuleHandleA(NULL);
	wc.hbrBackground = (HBRUSH)(COLOR_BTNFACE + 1);
	wc.hCursor = LoadCursor(NULL, IDC_ARROW);
	wc.lpszClassName = "MistPulseConfigWnd";
	RegisterClassA(&wc); // OK neu da register

	HWND hWnd = CreateWindowExA(
		WS_EX_TOPMOST | WS_EX_TOOLWINDOW,
		"MistPulseConfigWnd",
		"MistPulse - Cai dat timer",
		WS_OVERLAPPED | WS_CAPTION | WS_SYSMENU | WS_VISIBLE,
		CW_USEDEFAULT, CW_USEDEFAULT, 390, 230,
		NULL, NULL, GetModuleHandleA(NULL), NULL);

	if (!hWnd)
	{
		LogMsg("ERROR khong tao duoc cua so Config");
		return;
	}

	MSG msg;
	while (IsWindow(hWnd) && GetMessageA(&msg, NULL, 0, 0) > 0)
	{
		if (!IsDialogMessageA(hWnd, &msg))
		{
			TranslateMessage(&msg);
			DispatchMessageA(&msg);
		}
		if (!IsWindow(hWnd))
			break;
	}
}

//---------------------------------------------------------------------

extern "C" __declspec(dllexport) void SetGetMenuRange(IntShort pFunc)
{
	GetMenuRange = pFunc;
}

extern "C" __declspec(dllexport) bool InitControl(void *oEngine, void *oSetup,
	void *oMainPlanner, void *oView)
{
	g_Engine = oEngine;
	g_Setup = oSetup;
	g_MainPlanner = oMainPlanner;
	g_MachView = oView;
	return true;
}

extern "C" __declspec(dllexport) void SetDoButton(VoidShort pFunc) { DoButton = pFunc; }
extern "C" __declspec(dllexport) void SetSetDRO(VoidShortDouble pFunc) { SetDRO = pFunc; }
extern "C" __declspec(dllexport) void SetGetDRO(DoubleShort pFunc) { GetDRO = pFunc; }
extern "C" __declspec(dllexport) void SetGetLED(BoolShort pFunc) { GetLED = pFunc; }
extern "C" __declspec(dllexport) void SetSetLED(VoidShortBool pFunc) { SetLED = pFunc; }
extern "C" __declspec(dllexport) void SetCode(VoidLPCSTR pFunc) { Code = pFunc; }

extern "C" __declspec(dllexport) char *SetProName(LPCSTR name)
{
	if (ProfileName)
	{
		free(ProfileName);
		ProfileName = NULL;
	}
	if (name)
		ProfileName = _strdup(name);
	return PI_PLUGINNAME;
}

extern "C" __declspec(dllexport) void PostInitControl()
{
	g_PhaseStartMs = 0;
	g_MistOn = false;
	g_TimerArmed = false;
	g_CycleCount = 0;
	g_LastWant = false;
	g_IdleLogTicks = 0;
	g_UpdateSeen = false;
	g_IniReloadTicks = 0;
	WriteTimerFlag(false);
	LoadIni();
	SaveIni();

	g_MenuBase = 0;
	if (GetMenuRange)
	{
		g_MenuBase = GetMenuRange(3);
		LogMsg("Menu: Start=%d Stop=%d Settings=%d",
			g_MenuBase, g_MenuBase + 1, g_MenuBase + 2);
	}

	LogMsg("========== PLUGIN LOADED ==========");
	LogMsg("timer OnMs=%d OffMs=%d  ini=%s", g_OnMs, g_OffMs, MIST_INI_FILE);
	LogMsg("Cach doi timer: Config Plugins -> CONFIG (don vi ms)");
}

extern "C" __declspec(dllexport) void Config()
{
	ShowConfigDialog();
}

extern "C" __declspec(dllexport) void StopPlug(void)
{
	LogMsg("PLUGIN UNLOAD");
	DisarmTimer("Unload");
	if (ProfileName)
	{
		free(ProfileName);
		ProfileName = NULL;
	}
}

extern "C" __declspec(dllexport) void Update()
{
	if (!Code && !DoButton)
		return;

	if (!g_UpdateSeen)
	{
		g_UpdateSeen = true;
		LogMsg("Update() OK");
	}

	if (++g_IniReloadTicks >= UPDATE_HZ * 2)
	{
		g_IniReloadTicks = 0;
		const int oldOn = g_OnMs;
		const int oldOff = g_OffMs;
		LoadIni();
		if (oldOn != g_OnMs || oldOff != g_OffMs)
		{
			g_PhaseStartMs = GetTickCount();
			LogMsg("INI reload  OnMs=%d OffMs=%d", g_OnMs, g_OffMs);
		}
	}

	bool flagExists = false;
	const bool flagOn = ReadFlagFile(&flagExists);

	if (flagOn != g_LastWant)
	{
		LogMsg("FLAG change -> %d  (file %s)",
			flagOn ? 1 : 0, flagExists ? "OK" : "MISSING");
		g_LastWant = flagOn;
	}

	if (!g_TimerArmed)
	{
		if (flagOn)
		{
			ArmTimer("macro flag");
			return;
		}

		if (++g_IdleLogTicks >= UPDATE_HZ * 5)
		{
			g_IdleLogTicks = 0;
			LogMsg("WAITING  flag=0  On=%dms Off=%dms", g_OnMs, g_OffMs);
		}
		return;
	}

	g_IdleLogTicks = 0;

	if (!flagOn)
	{
		DisarmTimer("macro flag");
		return;
	}

	const DWORD held = ElapsedMs(g_PhaseStartMs);
	const int limit = PhaseLimitMs();
	if (held < (DWORD)limit)
		return;

	LogMsg("PHASE %s -> %s  held=%lums (limit=%dms)",
		g_MistOn ? "ON" : "OFF",
		g_MistOn ? "OFF" : "ON",
		(unsigned long)held,
		limit);

	ApplyMist(!g_MistOn);
}

extern "C" __declspec(dllexport) void Notify(int id)
{
	if (g_MenuBase == 0)
		return;

	if (id == g_MenuBase)
	{
		LogMsg("Notify: menu START");
		ArmTimer("menu");
	}
	else if (id == g_MenuBase + 1)
	{
		LogMsg("Notify: menu STOP");
		DisarmTimer("menu");
	}
	else if (id == g_MenuBase + 2)
	{
		LogMsg("Notify: menu SETTINGS");
		ShowConfigDialog();
	}
}

extern "C" __declspec(dllexport) void DoDwell(double /*time*/) {}

extern "C" __declspec(dllexport) void Reset()
{
	LogMsg("RESET");
	DisarmTimer("Reset");
}

extern "C" __declspec(dllexport) void JogOn(short, short, double) {}
extern "C" __declspec(dllexport) void JogOff(short) {}
extern "C" __declspec(dllexport) void Purge(short) {}
extern "C" __declspec(dllexport) void Probe() {}
extern "C" __declspec(dllexport) void Home(short) {}

BOOL APIENTRY DllMain(HMODULE hModule, DWORD reason, LPVOID)
{
	if (reason == DLL_PROCESS_ATTACH)
	{
		DisableThreadLibraryCalls(hModule);
		g_TimerArmed = false;
		g_MistOn = false;
		g_PhaseStartMs = 0;
		g_CycleCount = 0;
		g_MenuBase = 0;
		g_OnMs = 1000;
		g_OffMs = 5000;
	}
	return TRUE;
}
