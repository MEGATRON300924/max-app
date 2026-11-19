import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'auth_service.dart';

class MaxUiPreferences {
  static final ValueNotifier<bool> compact=ValueNotifier(false);
  static final ValueNotifier<bool> reduceMotion=ValueNotifier(false);
  static Future<void> load() async {
    compact.value=(await MaxPreferences.getString('density',fallback:'comfortable'))=='compact';
    reduceMotion.value=await MaxPreferences.getBool('reduceMotion',fallback:false);
  }
  static Future<void> setDensity(String value) async {
    await MaxPreferences.set('density',value);
    compact.value=value=='compact';
  }
  static Future<void> setReduceMotion(bool value) async {
    await MaxPreferences.set('reduceMotion',value);
    reduceMotion.value=value;
  }
}

class MaxPreferences {
  static String key(String name) {
    final user=MaxAuthService.instance.user;
    final identity=(user?.id.isNotEmpty==true?user!.id:user?.email??'guest')
      .toLowerCase().replaceAll(RegExp(r'[^a-z0-9._@-]'),'_');
    return 'max_settings_preferences_v1:$identity:$name';
  }

  static Future<bool> getBool(String name,{required bool fallback}) async {
    final prefs=await SharedPreferences.getInstance();
    return prefs.getBool(key(name))??fallback;
  }

  static Future<String> getString(String name,{required String fallback}) async {
    final prefs=await SharedPreferences.getInstance();
    return prefs.getString(key(name))??fallback;
  }

  static Future<void> set(String name,Object value) async {
    final prefs=await SharedPreferences.getInstance();
    if(value is bool)await prefs.setBool(key(name),value);
    if(value is String)await prefs.setString(key(name),value);
  }
}
