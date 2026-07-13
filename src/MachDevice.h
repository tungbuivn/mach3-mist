#pragma once

#include "stdafx.h"

#define PI_PLUGINNAME "MistPulse"

typedef void (__cdecl *VoidShort)(short);
typedef int (__cdecl *IntShort)(short);
typedef double (__cdecl *DoubleShort)(short);
typedef void (__cdecl *VoidShortDouble)(short, double);
typedef bool (__cdecl *BoolShort)(short);
typedef void (__cdecl *VoidLPCSTR)(LPCSTR);
typedef void (__cdecl *VoidShortBool)(short, bool);

static const short OEM_MIST_ON  = 226;
static const short OEM_MIST_OFF = 227;
static const short OEM_LED_MIST = 12;

static const int UPDATE_HZ = 10;

#define MIST_FLAG_FILE "C:\\Mach3\\MistPulse.flag"
#define MIST_LOG_FILE  "C:\\Mach3\\MistPulse.log"
#define MIST_INI_FILE  "C:\\Mach3\\MistPulse.ini"

extern VoidShort DoButton;
extern IntShort GetMenuRange;
extern DoubleShort GetDRO;
extern VoidShortDouble SetDRO;
extern BoolShort GetLED;
extern VoidShortBool SetLED;
extern VoidLPCSTR Code;
extern char *ProfileName;
