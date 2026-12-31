import SwiftUI
import WebKit
import Charts
import UniformTypeIdentifiers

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
    var body: some Scene {
        WindowGroup {
            TabView {
                LibraryScreen().tabItem { Label("التمارين",systemImage:"dumbbell.fill") }
                Records().tabItem { Label("السجل",systemImage:"chart.bar.fill") }
                Measurements().tabItem { Label("القياسات",systemImage:"ruler") }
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
