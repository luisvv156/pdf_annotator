enum AiEngineMode {
  localStable,
  onDeviceExperimental,
}

class AiEngineConfig {
  const AiEngineConfig._();

  // TODO: Cuando implementes un modelo on-device real, cambia este valor.
  static const AiEngineMode mode = AiEngineMode.localStable;

  static String get engineLabel {
    switch (mode) {
      case AiEngineMode.localStable:
        return 'IA local estable';
      case AiEngineMode.onDeviceExperimental:
        return 'On-device beta';
    }
  }
}
