/// Set with --dart-define=SMS_API_BASE_URL=https://your-api.example.com
/// The default is for the Android emulator only.
const smsApiBaseUrl = String.fromEnvironment(
  'SMS_API_BASE_URL',
  defaultValue: bool.fromEnvironment('dart.vm.product')
      ? ''
      : 'http://10.0.2.2:8000',
);
