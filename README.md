# Tallyfox

Tallyfox is an offline bill splitter for iPhone. Start with an empty ledger or try a sample dinner. Select a person to record all or part of a payment. Recording a payment changes the balance without moving money.

## Development

Open `Tallyfox/CalicoSplit.xcodeproj` and select the shared **Tallyfox** scheme. Run `swift test --package-path Tallyfox` for the ledger tests. The iOS build includes the widget and dinner Live Activity.

## TestFlight

The TestFlight workflow runs ledger tests and a simulator build on main. A main-branch push whose subject starts with `[testflight] ` also archives, uploads and checks Apple processing. Manual runs upload only when **publish** is selected. The build number comes from the workflow run number.

This project reuses the Calico Clock beta app record. Installing this beta replaces the clock app on the device. Clock records are not imported into the expense ledger. The previous release is preserved on [the Calico Clock archive branch](https://github.com/nrtak/mailtime/tree/archive/calico-clock-before-tallyfox).
