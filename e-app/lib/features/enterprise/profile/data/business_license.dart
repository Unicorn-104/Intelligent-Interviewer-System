import '../../../../core/network/enterprise_api_client.dart';
import 'company_logo.dart';

/// 营业执照图片沿用企业 Logo 的格式、大小与上传通道，仅替换用户可见文案。
Future<CompanyLogo?> pickBusinessLicense() =>
    _withLicenseLabel(pickCompanyLogo);

Future<CompanyLogo?> captureBusinessLicense() =>
    _withLicenseLabel(captureCompanyLogo);

Future<String> uploadBusinessLicense(
  CompanyLogo image, {
  EnterpriseApiClient? client,
}) => uploadCompanyLogo(image, client: client);

Future<CompanyLogo?> _withLicenseLabel(
  Future<CompanyLogo?> Function() pick,
) async {
  try {
    return await pick();
  } on FormatException catch (error) {
    throw FormatException(
      error.message.replaceAll('公司 Logo', '营业执照'),
      error.source,
      error.offset,
    );
  }
}
