# Keepsake
Ask your photos a question, like "When did I last see Sam?", and get the answer without any photo leaving your iPhone.

Swift, SwiftUI, PhotoKit, Vision, MapKit, Natural Language and Speech. iOS 17 or later. Built with Claude Code.

## How it works
1. **Read:** PhotoKit lists your photos. Vision finds what is in each one and reads any text, on the phone.
2. **Save:** The index is one encrypted file that is kept out of iCloud backups.
3. **Ask:** `QueryParser` turns "dogs from last summer" into a word and a date range.
4. **Rank:** `SearchEngine` orders matches by how strong the evidence is: your own label, what Vision saw, the place, text in the photo, then a word with a close meaning. Every result says why it matched.

## Run it
Open `Keepsake.xcodeproj` and press Run. `xcodebuild test -scheme Keepsake -destination 'platform=iOS Simulator,name=iPhone 17'` runs 22 unit tests and 1 UI test (the UI test needs a dog photo in the simulator).

## Limits
- Opening a photo asks Apple for its map and place name, so Apple can see that area. You can search a place after you open a photo taken there. Photos still stay on the phone.
- Tested in the simulator so far. Voice and offline search on a real iPhone are next.
- The simulator's image classifier is broken on iOS 26.2, so the simulator only recognizes dogs and cats. A real phone uses the full classifier.
- Photos stored only in iCloud are skipped, because downloading them would use the network.
- Vision misses some things. It doesn't know people's names, which is why you can add your own labels.
