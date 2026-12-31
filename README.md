# عَدّة | Adda

An Arabic SwiftUI iPhone exercise viewer and local journal. The app uses an offline WebKit viewer for motion clips. No accounts, signing secrets or exercise history are included. Entries and body measurements live in Documents/Adda.json in the app's sandbox. JSON exports may contain personal information. Keep them private.

The shared App scheme builds on iOS 16+. GitHub Actions produces an unsigned App.ipa and a numbered release on main. The release workflow requires write access to repository contents.

The viewer adapts [TalktoFit 3D Exercises](https://github.com/cihataykas/talktofit-3d-exercises) with a software fallback. The data segments are loaded in numerical order. See App/Viewer/LICENSE.txt, gym.txt and three.txt for the respective licenses.
