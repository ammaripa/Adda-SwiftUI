import SwiftUI
import WebKit
import Charts
import UniformTypeIdentifiers
import HealthKit

struct Move: Codable, Identifiable {
    let id: Int
    let name, en, muscle, setup: String
    let note: String?
}
struct Entry: Identifiable, Codable {
    var id = UUID()
    var when = Date()
    let movement: Int
    var sets: [Lift] = [Lift(),Lift(),Lift()]
    var source: String? = nil
}
struct Lift: Identifiable, Codable {
    var id = UUID()
    var kg: Double = 0
    var reps = 0
}
struct Reading: Identifiable, Codable {
    var id = UUID()
    var when = Date()
    var weight: Double = 0
    var muscle: Double = 0
    var fat: Double = 0
    var source: String? = nil
}
struct Archive: Codable {
    var entries: [Entry] = []
    var readings: [Reading] = []
}
let folder = Bundle.main.resourceURL!.appendingPathComponent("Viewer", isDirectory: true)
let teal = Color(red: 0.03, green: 0.39, blue: 0.36)

@MainActor final class Store: ObservableObject {
    @Published var data = Archive()
    @Published var error = false
    let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("Adda.json")
    let moves: [Move]
    init() {
        moves = (try? JSONDecoder().decode([Move].self,from: Data(contentsOf:folder.appendingPathComponent("moves.json")))) ?? []
        if FileManager.default.fileExists(atPath:url.path) {
            do { data = try JSONDecoder().decode(Archive.self, from: Data(contentsOf:url)) }
            catch { self.error = true }
        }
    }
    @discardableResult func save(_ next:Archive) -> Bool {
        do {
            try JSONEncoder().encode(next).write(to:url, options:.atomic)
            data = next
            return true
        } catch { self.error = true; return false }
    }
    func restore(_ result:Result<URL,Error>) {
        do {
            let file = try result.get()
            let access = file.startAccessingSecurityScopedResource()
            defer { if access { file.stopAccessingSecurityScopedResource() } }
            let input = try JSONDecoder().decode(Archive.self,from:Data(contentsOf:file))
            var next = data
            for item in input.entries where !next.entries.contains(where:{$0.id == item.id}) {
                guard moves.indices.contains(item.movement), !item.sets.isEmpty,
                      item.sets.allSatisfy({$0.reps > 0 && $0.kg >= 0}) else { throw CocoaError(.fileReadCorruptFile) }
                next.entries.append(item)
            }
            for item in input.readings where !next.readings.contains(where:{$0.id == item.id}) {
                guard item.weight > 0, item.muscle > 0, item.weight >= item.muscle, (0...100).contains(item.fat) else { throw CocoaError(.fileReadCorruptFile) }
                next.readings.append(item)
            }
            save(next)
        } catch { self.error = true }
    }
}
@main struct AddaApp: App {
    @StateObject var store = Store()
    @State var tab = ProcessInfo.processInfo.arguments.contains("-tab-records") ? 1
        : ProcessInfo.processInfo.arguments.contains("-tab-measurements") ? 2
        : ProcessInfo.processInfo.arguments.contains("-tab-sync") ? 3 : 0
    var body: some Scene {
        WindowGroup {
            TabView(selection:$tab) {
                LibraryScreen().tabItem { Label("التمارين",systemImage:"dumbbell.fill") }.tag(0)
                Records().tabItem { Label("السجل",systemImage:"chart.bar.fill") }.tag(1)
                Measurements().tabItem { Label("القياسات",systemImage:"ruler") }.tag(2)
                SyncScreen().tabItem { Label("الربط",systemImage:"arrow.triangle.2.circlepath") }.tag(3)
            }
            .tint(teal).environmentObject(store)
            .environment(\.layoutDirection,.rightToLeft)
            .environment(\.locale,Locale(identifier:"ar_SA"))
            .alert("تعذرت قراءة البيانات أو حفظها",isPresented:$store.error) { Button("حسنًا") {} }
        }
    }
}
struct LibraryScreen:View {
    @EnvironmentObject var store:Store
    @State var day = 0
    @State var showInfo = false
    let days = ["الجمعة","السبت","الأحد","الاثنين"]
    let groups = ["الصدر والترايسبس","الظهر والبايسبس","الأرجل والبطن","الأكتاف والساعد"]
    let ranges = [0..<5,5..<10,10..<17,17..<22]
    var body:some View {
        NavigationStack {
            List {
                Section {
                    Label("وضع الاستعراض",systemImage:"eye").foregroundStyle(teal)
                    Picker("اليوم",selection:$day) {
                        ForEach(0..<4,id:\.self) { n in Text(days[n]).tag(n) }
                    }.pickerStyle(.segmented)
                }
                Section(groups[day]) {
                    ForEach(store.moves.filter { ranges[day].contains($0.id) }) { m in
                        NavigationLink { Detail(move:m) } label: {
                            HStack {
                                Image(systemName:"cube.transparent").foregroundStyle(teal)
                                VStack(alignment:.leading,spacing:5) {
                                    Text(m.name).font(.headline)
                                    Text(m.en).font(.caption).foregroundStyle(.secondary)
                                }
                            }.padding(.vertical,6)
                        }
                    }
                }
            }.navigationTitle("عَدّة")
            .toolbar { Button { showInfo = true } label: { Image(systemName:"info.circle") } }
            .sheet(isPresented:$showInfo) {
                ScrollView {
                    Text("عَدّة").font(.title.bold())
                    Text("النماذج توضيحية، وألوان العضلات تقريبية. جميع سجلاتك محفوظة على الجهاز.")
                    Text("TalktoFit · Gym3D · Three.js").bold().padding()
                    ForEach(["LICENSE.txt","gym.txt","three.txt"],id:\.self) { name in
                        Text((try? String(contentsOf:folder.appendingPathComponent(name),encoding:.utf8)) ?? "").font(.caption).padding()
                    }
                }.padding()
            }
        }
    }
}
struct Motion: UIViewRepresentable {
    let index:Int
    func makeUIView(context:Context)->WKWebView {
        let view = WKWebView()
        view.scrollView.isScrollEnabled = false
        var page = URLComponents(url:folder.appendingPathComponent("index.html"),resolvingAgainstBaseURL:false)!
        page.fragment = String(index)
        view.loadFileURL(page.url!,allowingReadAccessTo:folder)
        return view
    }
    func updateUIView(_ uiView:WKWebView,context:Context) {}
}
struct Detail:View {
    let move:Move
    @State var adding=false
    @EnvironmentObject var store:Store
    var history:[Entry] { store.data.entries.filter{$0.movement == move.id}.sorted{$0.when < $1.when} }
    var body:some View {
        ScrollView {
            VStack(alignment:.leading,spacing:14) {
                Text(move.en).foregroundStyle(.secondary)
                Motion(index:move.id).frame(height:350).clipShape(RoundedRectangle(cornerRadius:20))
                Text(move.muscle).font(.headline)
                Text(move.setup)
                if let note=move.note { Text(note).font(.footnote).foregroundStyle(.secondary) }
                Button("إضافة جلسة للسجل") { adding=true }.buttonStyle(.borderedProminent)
                if !history.isEmpty {
                    Text("آخر مجموعة في كل جلسة").bold()
                    Chart(history) { row in
                        PointMark(x:.value("التاريخ",row.when),y:.value(move.id == 16 ? "العدات":"كجم",move.id == 16 ? Double(row.sets.last?.reps ?? 0) : (row.sets.last?.kg ?? 0)))
                    }.frame(height:145).foregroundStyle(teal)
                    ForEach(history.reversed()) { entry in Summary(entry:entry) }
                }
            }.padding()
        }.navigationTitle(move.name).navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented:$adding) { EntryEditor(entry:Entry(movement:move.id)) }
    }
}
struct Summary:View {
    let entry:Entry
    var body:some View {
        VStack(alignment:.leading) {
            Text(entry.when,style:.date).font(.caption).foregroundStyle(.secondary)
            ForEach(entry.sets) { s in
                HStack {
                    Text(s.kg == 0 ? "وزن الجسم" : s.kg.formatted() + " كجم")
                    Spacer()
                    Text(String(s.reps) + " عدة")
                }
            }
        }.padding(.vertical,5)
    }
}
struct EntryEditor:View {
    @State var entry:Entry
    @EnvironmentObject var store:Store
    @Environment(\.dismiss) var dismiss
    var body:some View {
        NavigationStack {
            Form {
                DatePicker("التاريخ",selection:$entry.when,in:...Date(),displayedComponents:.date)
                Section("المجموعات · اترك الوزن صفرًا لوزن الجسم") {
                    ForEach($entry.sets) { $s in
                        HStack {
                            Text("كجم")
                            TextField("كجم",value:$s.kg,format:.number).keyboardType(.decimalPad)
                            Text("العدات")
                            TextField("عدة",value:$s.reps,format:.number).keyboardType(.numberPad)
                        }
                    }.onDelete { entry.sets.remove(atOffsets:$0) }
                    Button("إضافة مجموعة") { entry.sets.append(Lift()) }
                }
            }.navigationTitle("تسجيل جلسة")
            .toolbar {
                Button("حفظ") {
                    var next = store.data
                    next.entries.append(entry)
                    if store.save(next) { dismiss() }
                }.disabled(entry.sets.isEmpty || entry.sets.contains{$0.reps < 1 || $0.kg < 0})
            }
        }
    }
}
struct Records:View {
    @EnvironmentObject var store:Store
    @State var importing=false
    var ordered:[Entry] { store.data.entries.sorted{$0.when > $1.when} }
    var body:some View {
        NavigationStack {
            List {
                Section("نسخة محلية للجلسات والقياسات") {
                    Button("استعادة نسخة عَدّة JSON") { importing=true }
                    if !store.data.entries.isEmpty || !store.data.readings.isEmpty {
                        ShareLink(item:store.url) { Label("تصدير نسخة",systemImage:"square.and.arrow.up") }
                    }
                }
                if ordered.isEmpty { Text("لا توجد جلسات محفوظة بعد.") }
                ForEach(ordered) { row in
                    VStack(alignment:.leading) {
                        Text(store.moves.first(where:{$0.id == row.movement})?.name ?? "جلسة").bold()
                        Summary(entry:row)
                    }
                }.onDelete { offsets in
                    let ids = offsets.map{ordered[$0].id}
                    var next=store.data
                    next.entries.removeAll{ids.contains($0.id)}
                    store.save(next)
                }
            }.navigationTitle("سجل الأداء")
            .fileImporter(isPresented:$importing,allowedContentTypes:[.json]) { result in store.restore(result) }
        }
    }
}
struct Measurements:View {
    @EnvironmentObject var store:Store
    @State var reading=Reading()
    var rows:[Reading] { store.data.readings.sorted{$0.when > $1.when} }
    var body:some View {
        NavigationStack {
            Form {
                Section("إضافة قياس InBody") {
                    DatePicker("التاريخ",selection:$reading.when,in:...Date(),displayedComponents:.date)
                    HStack { Text("الوزن (كجم)");TextField("الوزن",value:$reading.weight,format:.number) }
                    HStack { Text("العضلات (كجم)");TextField("العضلات",value:$reading.muscle,format:.number) }
                    HStack { Text("الدهون (%)");TextField("الدهون",value:$reading.fat,format:.number) }
                    Button("حفظ القياس") {
                        var next=store.data
                        next.readings.append(reading)
                        if store.save(next) { reading=Reading() }
                    }.disabled(reading.muscle <= 0 || reading.muscle > reading.weight || !(0...100).contains(reading.fat))
                }.keyboardType(.decimalPad)
                Section("تاريخ القياسات") {
                    ForEach(rows) { r in
                        VStack(alignment:.leading) {
                            Text(r.when,style:.date).bold()
                            Text("الوزن " + r.weight.formatted() + " كجم")
                            Text("العضلات " + r.muscle.formatted() + " كجم")
                            Text("الدهون " + r.fat.formatted() + "%")
                        }
                    }.onDelete { offsets in
                        let ids=offsets.map{rows[$0].id}
                        var next=store.data
                        next.readings.removeAll{ids.contains($0.id)}
                        store.save(next)
                    }
                }
            }.navigationTitle("قياسات الجسم")
        }
    }
}

// MARK: - Lyfta + InBody (HealthKit) integration

struct FlexDouble: Codable {
    var value: Double
    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let d = try? c.decode(Double.self) { value = d }
        else if let s = try? c.decode(String.self) { value = Double(s) ?? 0 }
        else { value = 0 }
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer(); try c.encode(value)
    }
}
struct LyftaResponse: Codable {
    var total_pages: Int?
    var workouts: [LyftaWorkout]
}
struct LyftaWorkout: Codable {
    var id: FlexDouble
    var workout_perform_date: String
    var exercises: [LyftaExercise]
}
struct LyftaExercise: Codable {
    var excercise_name: String?
    var exercise_name: String?
    var sets: [LyftaSet]
    var name: String { excercise_name ?? exercise_name ?? "" }
}
struct LyftaSet: Codable {
    var weight: FlexDouble?
    var reps: FlexDouble?
    var is_completed: Bool?
}

func normalized(_ s: String) -> String {
    s.lowercased()
        .replacingOccurrences(of: "°", with: "")
        .components(separatedBy: CharacterSet.alphanumerics.inverted)
        .filter { !$0.isEmpty }.joined(separator: " ")
}

// Common Lyfta naming variants -> move id (first occurrence)
let lyftaAliases: [String:Int] = [
    "cable incline bench press":0, "incline cable bench press":0, "incline cable press":0,
    "seated cable chest press":1, "cable chest press":1, "seated cable press":1,
    "high to low cable fly":2, "cable fly":2, "cable crossover":2, "high cable fly":2,
    "single arm rope pushdown":3, "rope pushdown":3, "cable pushdown":3, "triceps pushdown":3, "single arm cable pushdown":3,
    "overhead rope extension":4, "cable overhead triceps extension":4, "overhead cable extension":4,
    "wide grip lat pulldown":5, "lat pulldown":5, "cable lat pulldown":5,
    "cable shrug":6, "shrug":6,
    "seated one arm row":7, "one arm cable row":7, "single arm cable row":7, "seated cable row":7,
    "single arm cable curl":8, "one arm cable curl":8, "cable curl":8,
    "one arm hammer curl":9, "hammer curl":9, "rope hammer curl":9, "cable hammer curl":9,
    "leg press 45":10, "leg press":10,
    "smith squat":11, "smith machine squat":11,
    "lying leg curl":12, "leg curl":12,
    "hip abduction":13, "cable hip abduction":13,
    "hip adduction":14, "cable hip adduction":14,
    "seated calf raise":15, "calf raise":15,
    "twisting crunch":16, "crunch":16, "bicycle crunch":16,
    "cable shoulder press":17, "shoulder press":17,
    "cable lateral raise":18, "lateral raise":18,
    "cable rear delt fly":19, "rear delt fly":19, "reverse fly":19,
    "cable wrist curl":21, "wrist curl":21
]

@MainActor final class Syncer: ObservableObject {
    @Published var status = ""
    @Published var busy = false
    @Published var lyftaKey: String {
        didSet { UserDefaults.standard.set(lyftaKey, forKey: "lyftaKey") }
    }
    init() { lyftaKey = UserDefaults.standard.string(forKey: "lyftaKey") ?? "" }

    func matchMove(_ name: String, moves: [Move]) -> Int? {
        let n = normalized(name)
        if let id = lyftaAliases[n] { return id }
        if let m = moves.first(where: { normalized($0.en) == n }) { return m.id }
        // token overlap fallback, require strong match
        let tokens = Set(n.split(separator: " ").map(String.init))
        var best: (Int, Double)? = nil
        for m in moves {
            let mt = Set(normalized(m.en).split(separator: " ").map(String.init))
            guard !mt.isEmpty else { continue }
            let score = Double(tokens.intersection(mt).count) / Double(max(tokens.count, mt.count))
            if score >= 0.75, best == nil || score > best!.1 { best = (m.id, score) }
        }
        return best?.0
    }

    func syncLyfta(store: Store) async {
        let key = lyftaKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { status = "الصق مفتاح Lyfta أولًا من my.lyfta.app/community/api"; return }
        busy = true; defer { busy = false }
        let fmt = ISO8601DateFormatter(); fmt.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let fmt2 = ISO8601DateFormatter()
        var next = store.data
        var added = 0, skipped = 0, unmatched = Set<String>()
        do {
            var page = 1, totalPages = 1
            repeat {
                var req = URLRequest(url: URL(string: "https://my.lyfta.app/api/v1/workouts?limit=100&page=\(page)")!)
                req.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
                let (data, resp) = try await URLSession.shared.data(for: req)
                guard let http = resp as? HTTPURLResponse, http.statusCode == 200 else {
                    status = "فشل الاتصال بـ Lyfta (رمز \((resp as? HTTPURLResponse)?.statusCode ?? 0)). تأكد من المفتاح."
                    return
                }
                let decoded = try JSONDecoder().decode(LyftaResponse.self, from: data)
                totalPages = decoded.total_pages ?? 1
                for w in decoded.workouts {
                    let date = fmt.date(from: w.workout_perform_date) ?? fmt2.date(from: w.workout_perform_date) ?? Date()
                    for ex in w.exercises {
                        guard let moveId = matchMove(ex.name, moves: store.moves) else {
                            if !ex.name.isEmpty { unmatched.insert(ex.name) }; continue
                        }
                        let lifts = ex.sets.filter { ($0.is_completed ?? true) && ($0.reps?.value ?? 0) > 0 }
                            .map { Lift(kg: $0.weight?.value ?? 0, reps: Int($0.reps?.value ?? 0)) }
                        guard !lifts.isEmpty else { continue }
                        let src = "lyfta-\(Int(w.id.value))-\(moveId)"
                        if next.entries.contains(where: { $0.source == src }) { skipped += 1; continue }
                        next.entries.append(Entry(when: date, movement: moveId, sets: lifts, source: src))
                        added += 1
                    }
                }
                page += 1
            } while page <= totalPages && page <= 20
            if added > 0 { _ = store.save(next) }
            status = "تمت مزامنة Lyfta: أُضيفت \(added) جلسة، وتخطّينا \(skipped) مكررة."
                + (unmatched.isEmpty ? "" : " تمارين غير مطابقة: \(unmatched.sorted().joined(separator: "، "))")
        } catch {
            status = "تعذرت مزامنة Lyfta: \(error.localizedDescription)"
        }
    }

    func syncHealth(store: Store) async {
        busy = true; defer { busy = false }
        guard HKHealthStore.isHealthDataAvailable() else {
            status = "بيانات صحتي غير متاحة على هذا الجهاز."
            return
        }
        let health = HKHealthStore()
        let types: [HKQuantityTypeIdentifier] = [.bodyMass, .bodyFatPercentage, .leanBodyMass]
        let readTypes = Set(types.compactMap { HKObjectType.quantityType(forIdentifier: $0) })
        do {
            try await health.requestAuthorization(toShare: [], read: readTypes)
        } catch {
            status = "تعذر الوصول لصحتي. إذا وقّعت التطبيق بطريقتك الخاصة قد تكون صلاحية HealthKit محذوفة من التوقيع؛ فعّل مزامنة InBody مع صحتي وجرّب، أو أدخل القياسات يدويًا. (\(error.localizedDescription))"
            return
        }
        func samples(_ id: HKQuantityTypeIdentifier) async -> [HKQuantitySample] {
            guard let type = HKObjectType.quantityType(forIdentifier: id) else { return [] }
            return await withCheckedContinuation { cont in
                let q = HKSampleQuery(sampleType: type, predicate: nil, limit: HKObjectQueryNoLimit,
                                      sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: true)]) { _, result, _ in
                    cont.resume(returning: (result as? [HKQuantitySample]) ?? [])
                }
                health.execute(q)
            }
        }
        let weights = await samples(.bodyMass)
        let fats = await samples(.bodyFatPercentage)
        let leans = await samples(.leanBodyMass)
        guard !weights.isEmpty else {
            status = "ما لقينا قياسات وزن في صحتي. فعّل مزامنة InBody مع تطبيق صحتي من إعدادات InBody، واسمح لعَدّة بالقراءة."
            return
        }
        var next = store.data
        var added = 0
        for w in weights {
            let src = "health-\(w.uuid.uuidString)"
            if next.readings.contains(where: { $0.source == src }) { continue }
            let kg = w.quantity.doubleValue(for: .gramUnit(with: .kilo))
            func nearest(_ list: [HKQuantitySample]) -> HKQuantitySample? {
                list.min(by: { abs($0.startDate.timeIntervalSince(w.startDate)) < abs($1.startDate.timeIntervalSince(w.startDate)) })
                    .flatMap { abs($0.startDate.timeIntervalSince(w.startDate)) < 86400 ? $0 : nil }
            }
            let fat = nearest(fats).map { $0.quantity.doubleValue(for: .percent()) * 100 } ?? 0
            let lean = nearest(leans).map { $0.quantity.doubleValue(for: .gramUnit(with: .kilo)) } ?? 0
            next.readings.append(Reading(when: w.startDate, weight: kg, muscle: lean, fat: fat, source: src))
            added += 1
        }
        if added > 0 { _ = store.save(next) }
        status = "تم استيراد قياسات InBody من صحتي: أُضيف \(added) قياس جديد (العضلات = الكتلة الخالية من الدهون)."
    }
}

struct SyncScreen: View {
    @EnvironmentObject var store: Store
    @StateObject var syncer = Syncer()
    var body: some View {
        NavigationStack {
            Form {
                Section("Lyfta") {
                    Text("أنشئ مفتاح API من my.lyfta.app/community/api والصقه هنا مرة وحدة، وبعدها المزامنة تجيب جلساتك تلقائيًا.")
                        .font(.footnote).foregroundStyle(.secondary)
                    SecureField("مفتاح Lyfta API", text: $syncer.lyftaKey)
                        .autocorrectionDisabled().textInputAutocapitalization(.never)
                    Button("مزامنة جلسات Lyfta") {
                        Task { await syncer.syncLyfta(store: store) }
                    }.disabled(syncer.busy)
                }
                Section("InBody عبر صحتي") {
                    Text("فعّل مزامنة InBody مع تطبيق صحتي، ثم اضغط الزر لاستيراد الوزن والدهون والكتلة الخالية من الدهون.")
                        .font(.footnote).foregroundStyle(.secondary)
                    Button("استيراد قياسات InBody من صحتي") {
                        Task { await syncer.syncHealth(store: store) }
                    }.disabled(syncer.busy)
                }
                if syncer.busy { ProgressView("جارٍ المزامنة…") }
                if !syncer.status.isEmpty {
                    Section("النتيجة") { Text(syncer.status).font(.footnote) }
                }
            }.navigationTitle("الربط والمزامنة")
        }
    }
}
