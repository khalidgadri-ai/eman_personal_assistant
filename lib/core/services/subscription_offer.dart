import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';

/// وحدة مدة التجربة المجانية كما يكتبها Google Play في `billingPeriod` (ISO 8601).
enum TrialUnit { day, week, month, year }

/// مدة التجربة المجانية، مثل 7 أيام أو أسبوع.
class TrialPeriod {
  const TrialPeriod(this.amount, this.unit);

  final int amount;
  final TrialUnit unit;

  static final RegExp _iso = RegExp(r'^P(\d{1,3})([DWMY])$');

  /// يقرأ `P3D` و`P1W` و`P1M` و`P1Y` (وحدة واحدة، كما يكتبها Google Play). [cycles] عدد مرات
  /// تكرار المرحلة (`billingCycleCount`): تجربة "أسبوع × 2" مدتها أسبوعان. أي صيغة أخرى ترجع null،
  /// فلا تُعرض التجربة ويُشترى الاشتراك من خطته الأساسية.
  static TrialPeriod? parse(String iso, {int cycles = 1}) {
    final match = _iso.firstMatch(iso.trim());
    if (match == null) return null;
    final amount = int.parse(match.group(1)!) * (cycles < 1 ? 1 : cycles);
    if (amount < 1) return null;
    final unit = switch (match.group(2)) {
      'D' => TrialUnit.day,
      'W' => TrialUnit.week,
      'M' => TrialUnit.month,
      _ => TrialUnit.year,
    };
    return TrialPeriod(amount, unit);
  }

  @override
  bool operator ==(Object other) => other is TrialPeriod && other.amount == amount && other.unit == unit;

  @override
  int get hashCode => Object.hash(amount, unit);

  @override
  String toString() => 'TrialPeriod($amount ${unit.name})';
}

/// ما تعرضه شاشة الاشتراك: الخطة الأساسية وسعرها الشهري دائمًا، وتجربة مجانية إن عرضها Google
/// Play على هذا الحساب (Google لا يرجّع إلا العروض التي يحق للحساب استعمالها).
class SubscriptionOffer {
  const SubscriptionOffer({
    required this.basePlan,
    required this.monthlyPrice,
    this.trial,
    this.trialPeriod,
  }) : assert((trial == null) == (trialPeriod == null));

  /// يُشترى حين لا توجد تجربة.
  final ProductDetails basePlan;

  /// السعر الشهري المتكرر للخطة الأساسية، منسَّقًا بعملة الحساب. لا يكون سعر مرحلة مجانية أبدًا.
  final String monthlyPrice;

  /// عرض التجربة المجانية، يُشترى بدل الخطة الأساسية حين يوجد.
  final ProductDetails? trial;
  final TrialPeriod? trialPeriod;

  ProductDetails get productToBuy => trial ?? basePlan;
}

/// يختار من نتيجة `queryProductDetails` ما يُعرض ويُشترى.
///
/// `in_app_purchase_android` يرجّع منتجًا لكل **عرض** داخل الاشتراك، وسعر كل منتج هو سعر **أول
/// مرحلة** في عرضه. أخذ أول منتج كما هو كان يعرض «مجانًا شهريًا» حين يأتي عرض التجربة أولًا،
/// ويبدأ تجربة دون ذكر مدتها ولا السعر بعدها. القواعد هنا:
/// - الخطة الأساسية هي العرض بلا `offerId`، وسعرها آخر مرحلة فيه (ويُفضَّل ما فترته شهر).
/// - التجربة عرض على الخطة نفسها، فيه مرحلتان بالضبط: الأولى مجانية بمدة نعرف قراءتها، والثانية
///   بسعر الخطة الأساسية نفسه. غير ذلك (خصم أول شهر، أو تجربة يليها سعر مخفّض) يُتجاهل، فيُشترى
///   من الخطة الأساسية بسعرها المعروض، حتى لا نعرض سعرًا غير الذي سيُخصم.
SubscriptionOffer? pickSubscriptionOffer(Iterable<ProductDetails> products) {
  final offers = <(GooglePlayProductDetails, SubscriptionOfferDetailsWrapper)>[];
  for (final product in products) {
    if (product is! GooglePlayProductDetails) continue;
    final index = product.subscriptionIndex;
    final details = product.productDetails.subscriptionOfferDetails;
    if (index == null || details == null || index >= details.length) continue;
    offers.add((product, details[index]));
  }

  if (offers.isEmpty) {
    // ليس من Google Play (لا يحدث في التطبيق اليوم): أول منتج له سعر حقيقي.
    final paid = products.where((p) => p.rawPrice > 0);
    if (paid.isEmpty) return null;
    return SubscriptionOffer(basePlan: paid.first, monthlyPrice: paid.first.price);
  }

  final bases = [
    for (final o in offers)
      if (o.$2.offerId == null && o.$2.pricingPhases.isNotEmpty && o.$2.pricingPhases.last.priceAmountMicros > 0) o,
  ];
  if (bases.isEmpty) return null;
  final base = bases.firstWhere(
    (o) => o.$2.pricingPhases.last.billingPeriod == 'P1M',
    orElse: () => bases.first,
  );
  final recurring = base.$2.pricingPhases.last;

  for (final (product, offer) in offers) {
    if (offer.offerId == null || offer.basePlanId != base.$2.basePlanId) continue;
    final phases = offer.pricingPhases;
    if (phases.length != 2) continue;
    final free = phases.first;
    final after = phases.last;
    if (free.priceAmountMicros != 0) continue;
    if (after.priceAmountMicros != recurring.priceAmountMicros ||
        after.priceCurrencyCode != recurring.priceCurrencyCode) {
      continue;
    }
    final period = TrialPeriod.parse(free.billingPeriod, cycles: free.billingCycleCount);
    if (period == null) continue;
    return SubscriptionOffer(
      basePlan: base.$1,
      monthlyPrice: recurring.formattedPrice,
      trial: product,
      trialPeriod: period,
    );
  }

  return SubscriptionOffer(basePlan: base.$1, monthlyPrice: recurring.formattedPrice);
}
