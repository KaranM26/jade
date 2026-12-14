#!/bin/sh
# Builds the iOS coverage table from the code. Usage: sh 2026-11-22-screen-coverage-table.sh [counts]
IOS=/Users/karanmody/Documents/Finance/finly-cloud/native/ios/JadeApp/Sources/JadeUI
REVIEWED="OverviewScreen OverviewCardsUI VerdictHero SavingsUI PlanUI SubscriptionsUI DebtsUI ShopUI SetupAndEntry OnboardingFlow RecapView ConnectBankFlow PurchaseSheet ImportScreen HistoryScreen AskSheet StatementImportSheet CorrectionsUI NotificationsUI ModulesUI ReceiptScanSheet AccountUI SettingsPagesUI AppLockUI LoginUI StaleBanner ConsentBanner BackupUI CategoriesUI AppearanceUI DemoUI JadeRootView PortfolioUI"
PARTIAL="HistoryChartsUI LegalUI"
MAXHELD="StockDetailUI PriceTargetsUI WatchlistUI"
# components / helpers that are not a screen, sheet, card or step the user sees as such
HELPERS="Legend Tile Row Fact BankLogo PrimaryButton Rise RiseIn DrawOn DeltaFlash TreeArt LoginWeather JadeCoin GroupHeaderRow GroupBar OverviewCardShape StatStrip Steps ShareSheet SliceRow TxRow Bubble ChatRow FlowChips StockSearchable SymbolSearchRows SearchHitRow PriceTargetMarker Group_ EmptyStateView SearchResults SavingsTreeView HarvestHead Working Outcome SendToDebtSheet_ PrivacyCover AskBarButton"
grep -nE "struct [A-Za-z0-9_]+: *View" $IOS/*.swift | sed -E "s#.*/([A-Za-z0-9_]+)\.swift:([0-9]+):.*struct ([A-Za-z0-9_]+).*#\1 \2 \3#" |
while read f l s; do
  kind=unit; for h in $HELPERS; do [ "$s" = "$h" ] && kind=helper; done
  st="not reviewed"; for r in $REVIEWED; do [ "$f" = "$r" ] && st="reviewed (code)"; done
  for m in $MAXHELD; do [ "$f" = "$m" ] && st="line only (Max-held at launch)"; done
  for p in $PARTIAL; do [ "$f" = "$p" ] && st="partial (code, strings only)"; done
  [ "$kind" = helper ] && st="helper (not counted)"
  printf "%s\t%s:%s\t%s\n" "$s" "$f" "$l" "$st"
done > /tmp/cov.tsv
if [ "$1" = counts ]; then
  echo "iOS view structs: $(wc -l < /tmp/cov.tsv)"
  echo "helpers: $(grep -c 'helper' /tmp/cov.tsv)"
  echo "counted units: $(grep -vc 'helper' /tmp/cov.tsv)"
  echo "reviewed (code): $(grep -c 'reviewed (code)' /tmp/cov.tsv)"
  echo "partial: $(grep -c 'partial' /tmp/cov.tsv)"
  echo "line only (Max-held): $(grep -c 'Max-held' /tmp/cov.tsv)"
  echo "not reviewed: $(grep -c 'not reviewed' /tmp/cov.tsv)"
else cat /tmp/cov.tsv; fi
