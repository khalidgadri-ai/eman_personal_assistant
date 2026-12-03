import 'package:eman_life_app/core/config/app_locale.dart';
import 'package:eman_life_app/core/services/subscription_offer.dart';
import 'package:eman_life_app/features/coach/coach_paywall_screen.dart';
import 'package:eman_life_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';

import 'helpers/test_storage.dart';
import 'helpers/widget_helpers.dart';

// عروض مبنية بالشكل نفسه الذي يرجّعه Google Play عبر in_app_purchase_android:
// منتج واحد لكل عرض، وسعره سعر أول مرحلة في العرض.

const _monthly = PricingPhaseWrapper(
  billingCycleCount: 0,
  billingPeriod: 'P1M',
  formattedPrice: 'SAR 19.99',
  priceAmountMicros: 19990000,
  priceCurrencyCode: 'SAR',
  recurrenceMode: RecurrenceMode.infiniteRecurring,
);

PricingPhaseWrapper _free(String period, {int cycles = 1}) => PricingPhaseWrapper(
      billingCycleCount: cycles,
      billingPeriod: period,
      formattedPrice: 'Free',
      priceAmountMicros: 0,
      priceCurrencyCode: 'SAR',
      recurrenceMode: RecurrenceMode.finiteRecurring,
    );

const _discount = PricingPhaseWrapper(
  billingCycleCount: 1,
  billingPeriod: 'P1M',
  formattedPrice: 'SAR 9.99',
  priceAmountMicros: 9990000,
  priceCurrencyCode: 'SAR',
  recurrenceMode: RecurrenceMode.finiteRecurring,
);

SubscriptionOfferDetailsWrapper _offer(String token, List<PricingPhaseWrapper> phases, {String? offerId}) =>
    SubscriptionOfferDetailsWrapper(
      basePlanId: 'monthly',
      offerId: offerId,
      offerTags: const [],
      offerIdToken: token,
      pricingPhases: phases,
    );

/// كل العروض في منتج واحد، بالترتيب الذي يرسله Google Play.
List<GooglePlayProductDetails> _products(List<SubscriptionOfferDetailsWrapper> offers) =>
    GooglePlayProductDetails.fromProductDetails(ProductDetailsWrapper(
      description: 'coach',
      name: 'Coach monthly',
      productId: 'eman_coach_monthly',
      productType: ProductType.subs,
      subscriptionOfferDetails: offers,
      title: 'Coach monthly',
    ));

String? _token(ProductDetails product) => (product as GooglePlayProductDetails).offerToken;

final _base = _offer('base-token', const [_monthly]);
final _weekTrial = _offer('trial-token', [_free('P1W'), _monthly], offerId: 'free-week');

void main() {
  group('pickSubscriptionOffer', () {
    test('a base plan alone: the monthly price, and the base plan is what gets bought', () {
      final offer = pickSubscriptionOffer(_products([_base]))!;

      expect(offer.monthlyPrice, 'SAR 19.99');
      expect(offer.trial, isNull);
      expect(offer.trialPeriod, isNull);
      expect(_token(offer.productToBuy), 'base-token');
    });

    test('a free trial listed first no longer shows as a free monthly price', () {
      final products = _products([_weekTrial, _base]);
      expect(products.first.price, 'Free', reason: 'this is what the paywall used to show');

      final offer = pickSubscriptionOffer(products)!;

      expect(offer.monthlyPrice, 'SAR 19.99');
      expect(offer.trialPeriod, const TrialPeriod(1, TrialUnit.week));
      expect(_token(offer.productToBuy), 'trial-token', reason: 'the trial is bought through its own offer');
      expect(_token(offer.basePlan), 'base-token');
    });

    test('a first-month discount is ignored: the base plan is bought at the price shown', () {
      final discount = _offer('discount-token', const [_discount, _monthly], offerId: 'half-price');

      final offer = pickSubscriptionOffer(_products([discount, _base]))!;

      expect(offer.trial, isNull);
      expect(offer.monthlyPrice, 'SAR 19.99');
      expect(_token(offer.productToBuy), 'base-token');
    });

    test('a trial followed by a reduced price is ignored, so the price after the trial is never wrong', () {
      final trialThenDiscount =
          _offer('mixed-token', [_free('P7D'), _discount, _monthly], offerId: 'trial-then-half');
      final trialThenOtherPrice = _offer('other-token', [_free('P7D'), _discount], offerId: 'trial-other');

      final offer = pickSubscriptionOffer(_products([trialThenDiscount, trialThenOtherPrice, _base]))!;

      expect(offer.trial, isNull);
      expect(_token(offer.productToBuy), 'base-token');
    });

    test('a trial whose length cannot be read is not offered', () {
      final odd = _offer('odd-token', [_free('P1DT12H'), _monthly], offerId: 'odd');

      expect(pickSubscriptionOffer(_products([odd, _base]))!.trial, isNull);
    });

    test('nothing to sell: no products, or no paid base plan', () {
      expect(pickSubscriptionOffer(const []), isNull);
      expect(pickSubscriptionOffer(_products([_weekTrial])), isNull, reason: 'no base plan to show a price for');
    });
  });

  group('TrialPeriod.parse', () {
    test('reads the periods Google Play writes', () {
      expect(TrialPeriod.parse('P3D'), const TrialPeriod(3, TrialUnit.day));
      expect(TrialPeriod.parse('P7D'), const TrialPeriod(7, TrialUnit.day));
      expect(TrialPeriod.parse('P1W'), const TrialPeriod(1, TrialUnit.week));
      expect(TrialPeriod.parse('P1M'), const TrialPeriod(1, TrialUnit.month));
      expect(TrialPeriod.parse('P1Y'), const TrialPeriod(1, TrialUnit.year));
    });

    test('a phase repeated twice lasts twice as long', () {
      expect(TrialPeriod.parse('P1W', cycles: 2), const TrialPeriod(2, TrialUnit.week));
      expect(TrialPeriod.parse('P1W', cycles: 0), const TrialPeriod(1, TrialUnit.week));
    });

    test('anything else is refused', () {
      for (final bad in ['', 'P0D', 'P1DT12H', '7 days', 'PT1H', 'P1H']) {
        expect(TrialPeriod.parse(bad), isNull, reason: bad);
      }
    });
  });

  group('trial length text', () {
    final ar = lookupAppLocalizations(AppLocale.arabic);
    final en = lookupAppLocalizations(AppLocale.english);

    test('Arabic', () {
      expect(trialLengthLabel(ar, const TrialPeriod(1, TrialUnit.week)), 'أسبوع');
      expect(trialLengthLabel(ar, const TrialPeriod(2, TrialUnit.week)), 'أسبوعين');
      expect(trialLengthLabel(ar, const TrialPeriod(3, TrialUnit.day)), '3 أيام');
      expect(trialLengthLabel(ar, const TrialPeriod(14, TrialUnit.day)), '14 يومًا');
      expect(trialLengthLabel(ar, const TrialPeriod(1, TrialUnit.month)), 'شهر');
    });

    test('English', () {
      expect(trialLengthLabel(en, const TrialPeriod(1, TrialUnit.week)), '1 week');
      expect(trialLengthLabel(en, const TrialPeriod(7, TrialUnit.day)), '7 days');
    });
  });

  group('paywall button', () {
    late TestStorage storage;
    setUp(() async => storage = await TestStorage.inMemory());
    tearDown(() => storage.dispose());

    Future<void> pumpPaywall(WidgetTester tester, SubscriptionOffer? offer, {bool english = false}) async {
      final screen = CoachPaywallScreen(loadOffer: (_) async => offer);
      if (!english) return pumpScreen(tester, screen);
      await tester.pumpWidget(MaterialApp(
        locale: AppLocale.english,
        supportedLocales: AppLocale.supported,
        localizationsDelegates: AppLocale.delegates,
        home: screen,
      ));
      await settle(tester);
    }

    String buttonText(WidgetTester tester) => tester
        .widget<Text>(find.descendant(of: find.byKey(const Key('pay_subscribe')), matching: find.byType(Text)))
        .data!;

    testWidgets('no trial: the real monthly price, and no trial line', (tester) async {
      await pumpPaywall(tester, pickSubscriptionOffer(_products([_base])));

      expect(buttonText(tester), 'اشترك الآن — SAR 19.99 شهريًا');
      expect(find.byKey(const Key('pay_trial_then')), findsNothing);
    });

    testWidgets('with a trial: its length on the button and the price after it underneath', (tester) async {
      await pumpPaywall(tester, pickSubscriptionOffer(_products([_weekTrial, _base])));

      expect(buttonText(tester), 'جرّب مجانًا لمدة أسبوع');
      final after = tester.widget<Text>(find.byKey(const Key('pay_trial_then'))).data!;
      expect(after, contains('SAR 19.99 شهريًا'));
      expect(after, contains('قبل نهاية التجربة'));
      expect(find.textContaining('Free'), findsNothing);
      expect(find.textContaining('مجانًا شهريًا'), findsNothing);
    });

    testWidgets('with a trial, in English', (tester) async {
      await pumpPaywall(tester, pickSubscriptionOffer(_products([_weekTrial, _base])), english: true);

      expect(buttonText(tester), 'Try free for 1 week');
      expect(tester.widget<Text>(find.byKey(const Key('pay_trial_then'))).data, contains('SAR 19.99 a month'));
    });

    testWidgets('nothing from Google Play: the button says so and is disabled', (tester) async {
      await pumpPaywall(tester, null);

      expect(buttonText(tester), 'الاشتراك غير متاح حاليًا');
      expect(tester.widget<ElevatedButton>(find.byKey(const Key('pay_subscribe'))).onPressed, isNull);
    });
  });
}
