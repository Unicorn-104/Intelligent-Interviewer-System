import 'package:flutter/material.dart';

SnackBar compactSnackBar(String message) {
  final width = (message.characters.length * 16 + 40)
      .clamp(128, 320)
      .toDouble();
  return SnackBar(
    duration: const Duration(milliseconds: 1500),
    width: width,
    content: Center(child: Text(message, textAlign: TextAlign.center)),
  );
}

/// 红色错误提示：自动消失，只保留一句直观结论。
SnackBar compactErrorSnackBar(String message) {
  final width = (message.characters.length * 14 + 76)
      .clamp(220, 340)
      .toDouble();
  return SnackBar(
    duration: const Duration(seconds: 2),
    width: width,
    elevation: 8,
    backgroundColor: AppColors.red,
    behavior: SnackBarBehavior.floating,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    content: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.error_outline_rounded, color: Colors.white, size: 18),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            message,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 13,
              height: 1.35,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    ),
  );
}

void showCompactError(BuildContext context, String message) {
  final messenger = ScaffoldMessenger.of(context);
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(compactErrorSnackBar(message));
}

abstract final class AppColors {
  static const memberBackground = Color(0xFFF7FAFF);
  static const memberBorder = Color(0xFFEBF0F8);
  static const memberSearch = Color(0xFFF0F4F9);
  static const memberPurple = Color(0xFF8770F5);
  // 部门详情的蓝色页头、环境光及统计卡。
  static const departmentHeaderStart = Color(0xFF0960D5);
  static const departmentHeaderEnd = Color(0xFF2C83FA);
  static const departmentBackground = Color(0xFFEAF3FF);
  static const departmentSky = Color(0xFFDDEBFF);
  static const departmentStat = Color(0xFFE8F2FF);
  static const departmentInk = Color(0xFF102A4D);
  static const publishBackground = Color(0xFFEAF3FF);
  static const publishField = Color(0xFFEDF3FC);
  static const publishBorder = Color(0xFFD6E5FF);
  static const publishBlueDeep = Color(0xFF174596);
  static const profileBackground = Color(0xFFF3F7FF);
  static const profileSky = Color(0xFFE4F0FF);
  static const profileCardWave = Color(0xFFDFECFF);
  // 消息中心的环境光、波纹与轻量分割线。
  static const messagesBackground = Color(0xFFEEF6FF);
  static const messagesSky = Color(0xFFDCEEFF);
  static const messagesWave = Color(0xFFCEE4FF);
  static const messagesDivider = Color(0xFFDCE9FC);
  static const messagesDot = Color(0xFFD5E5FF);
  static const messagesSystem = Color(0xFF13A89D);
  static const messagesSystemSoft = Color(0xFFDCF5F3);
  // 企业登录页的蓝白环境光与玻璃感表单。
  static const loginBackground = Color(0xFFEDF5FF);
  static const loginSky = Color(0xFFD5E7FF);
  static const loginBorder = Color(0xFFCEDCF1);
  static const loginBlue = Color(0xFF2878F0);
  static const loginBlueLight = Color(0xFF5BA5FF);
  static const loginInk = Color(0xFF0C2855);
  // 首页独立色板，避免改变其他业务页面的既有语义色。
  static const homePrimary = Color(0xFF2563EB);
  static const homeBlue = Color(0xFF76A7FF);
  static const homeBackground = Color(0xFFF6F8FC);
  static const homeInk = Color(0xFF14223B);
  static const homeMuted = Color(0xFF7C899E);
  static const homeSubtle = Color(0xFFAAB5C5);
  static const homeSalary = Color(0xFFF08A35);
  static const homeSuccess = Color(0xFF20A779);
  static const homeWarning = Color(0xFFF39A42);
  static const homeBorder = Color(0xFFE8EDF5);
  static const homeBlueSoft = Color(0xFFEDF3FF);
  static const homeOrangeSoft = Color(0xFFFFEBD2);
  static const homeGreenSoft = Color(0xFFDBF5E5);
  static const homeSky = Color(0xFFE0EBFF);
  static const homeSearchFill = Color(0xFFF0F3F8);
  static const homeBlueDeep = Color(0xFF1648AF);
  static const homePurpleSoft = Color(0xFFF0EAFF);
  static const homeSalaryOrange = Color(0xFFF08A35);
  static const jobsBackground = Color(0xFFF3F7FF);
  static const jobsHot = Color(0xFFF34842);
  static const jobsHotSoft = Color(0xFFFFEEEE);
  static const ink = Color(0xFF080808);
  static const brand = Color(0xFF1A3C6E);
  static const brandDeep = Color(0xFF102D53);
  static const interactive = Color(0xFF2B7FFF);
  static const body = Color(0xFF172B4D);
  static const bodySoft = Color(0xFF4D5F78);
  static const muted = Color(0xFF6B7A90);
  static const canvas = Color(0xFFFFFFFF);
  static const background = Color(0xFFF5F7FA);
  static const hairline = Color(0xFFE6EBF2);
  static const primarySoft = Color(0xFFEAF2FF);
  static const purple = Color(0xFF7A3DFF);
  static const orange = Color(0xFFFF6B00);

  /// 岗位详情/发布页主强调色（青绿色），参考 BOSS 直聘风格。
  static const teal = Color(0xFF00BFA5);
  static const tealDeep = Color(0xFF009688);
  static const tealSoft = Color(0xFFE0F5F2);

  /// 危险操作的浅红底。
  static const dangerSoft = Color(0xFFFDECEC);

  /// 表单页浅灰蓝背景与浅色输入框底。
  static const pageBackground = Color(0xFFF4F7FB);
  static const fieldBackground = Color(0xFFF6F8FC);
  static const green = Color(0xFF1B9A72);
  static const warningSoft = Color(0xFFFFF4E5);
  static const red = Color(0xFFEE1D36);

  static const interactiveSoft = primarySoft;
  static const textPrimary = body;
  static const textSecondary = bodySoft;
  static const textMuted = muted;
  static const success = green;
  static const warning = Color(0xFFD7811D);
  static const error = red;
  static const accentOrange = orange;
  static const accentPurple = purple;
}

abstract final class AppTheme {
  static ThemeData get light {
    const scheme = ColorScheme.light(
      primary: AppColors.interactive,
      onPrimary: Colors.white,
      secondary: AppColors.purple,
      error: AppColors.red,
      surface: AppColors.canvas,
      onSurface: AppColors.ink,
      outline: AppColors.hairline,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: AppColors.background,
      fontFamilyFallback: const ['Inter', 'PingFang SC', 'Microsoft YaHei'],
      textTheme: const TextTheme(
        headlineMedium: TextStyle(
          color: AppColors.brand,
          fontSize: 24,
          fontWeight: FontWeight.w600,
        ),
        titleLarge: TextStyle(
          color: AppColors.brand,
          fontSize: 20,
          fontWeight: FontWeight.w600,
        ),
        titleMedium: TextStyle(
          color: AppColors.brand,
          fontSize: 16,
          fontWeight: FontWeight.w500,
        ),
        bodyLarge: TextStyle(color: AppColors.body, fontSize: 16, height: 1.5),
        bodyMedium: TextStyle(color: AppColors.body, fontSize: 14, height: 1.5),
        bodySmall: TextStyle(
          color: AppColors.muted,
          fontSize: 12,
          height: 1.45,
        ),
      ),
      cardTheme: const CardThemeData(
        margin: EdgeInsets.zero,
        elevation: 0,
        color: AppColors.canvas,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(8)),
          side: BorderSide(color: AppColors.hairline),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 46),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 46),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(minimumSize: const Size(44, 44)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.canvas,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(4)),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(4),
          borderSide: const BorderSide(color: AppColors.hairline),
        ),
      ),
      appBarTheme: const AppBarTheme(
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: AppColors.background,
        foregroundColor: AppColors.brand,
        centerTitle: false,
      ),
      navigationBarTheme: const NavigationBarThemeData(
        height: 68,
        backgroundColor: AppColors.canvas,
        indicatorColor: AppColors.primarySoft,
      ),
      snackBarTheme: const SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.ink,
        elevation: 6,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(12)),
        ),
        width: 180,
        insetPadding: EdgeInsets.only(bottom: 360),
        contentTextStyle: TextStyle(
          color: Colors.white,
          fontSize: 14,
          height: 1.4,
        ),
      ),
    );
  }
}
