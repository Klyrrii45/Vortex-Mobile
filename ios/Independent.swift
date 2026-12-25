import SwiftUI
import PhotosUI

struct Person: Decodable, Identifiable {
 let id:Int, nick:String, name:String
 let verified:Int, premium:Int, gift:String
 var banned:Int?
 var stars:Int?
 var title:String { name + (id == 1 ? " 👑" : verified == 1 ? " 🔹" : "") + (premium == 1 ? " ⭐" : "") + gift }
}
struct Last:Decodable { let body:String, stamp:Double }
struct Room:Decodable,Identifiable {
 let id:Int, kind:String
 var title:String?, user:Person?, last:Last?, unread:Int?, online:Bool?, creator:Int?
 var label:String { user?.title ?? title ?? "Чат" }
}
struct Msg:Decodable,Identifiable { let id:Int, uid:Int, name:String, body:String, stamp:Double }
struct Gift:Decodable,Identifiable {let serial:Int, model:Int, nick:String;var id:Int { serial }}
struct ResultData:Decodable {
 var error:String?,me:Person?,people:[Person]?,users:[Person]?,rooms:[Room]?,messages:[Msg]?,items:[Gift]?,closed:Int?,id:Int?,serial:Int?
 enum Keys:String,CodingKey {case error,me,people,users,rooms,messages,items,closed,id,serial}
 init(from decoder:Decoder)throws{
 let c=try decoder.container(keyedBy:Keys.self)
 error=try? c.decode(String.self,forKey:.error)
 me=try? c.decode(Person.self,forKey:.me)
 people=try? c.decode([Person].self,forKey:.people)
 users=try? c.decode([Person].self,forKey:.users)
 rooms=try? c.decode([Room].self,forKey:.rooms)
 messages=try? c.decode([Msg].self,forKey:.messages)
 items=try? c.decode([Gift].self,forKey:.items)
 closed=try? c.decode(Int.self,forKey:.closed)
 id=try? c.decode(Int.self,forKey:.id)
 serial=try? c.decode(Int.self,forKey:.serial)
 }
}
let models=["🪐","🧸","🦋","🐲","💎","👑"]
let names=["Сатурн","Мишка","Аврора","Дракон","Сапфир","Корона"]
let prices=[75,100,150,200,250,500]
@MainActor final class Store:ObservableObject{
 @Published var me:Person?
 @Published var rooms=[Room]()
 @Published var messages=[Msg]()
 @Published var gifts=[Gift]()
 @Published var users=[Person]()
 @Published var notice=""
 @Published var closed=false
 var active=0
 let base="https://chat.95-170-96-49.sslip.io"
 @discardableResult func call(_ path:String,_ data:[String:Any]=[:]) async ->ResultData? {
 do{
 var req=URLRequest(url:URL(string:base+"/api/"+path)!)
 req.httpMethod="POST"
 req.setValue(base,forHTTPHeaderField:"Origin")
 req.setValue("application/json",forHTTPHeaderField:"Content-Type")
 req.httpBody=try JSONSerialization.data(withJSONObject:data)
 let (bytes,response)=try await URLSession.shared.data(for:req)
 if (response as? HTTPURLResponse)?.statusCode==401 {clear();return nil}
 let out=try JSONDecoder().decode(ResultData.self,from:bytes)
 if let error=out.error {notice=error;return nil}
 return out
 }catch{if !Task.isCancelled {notice="Проверь подключение к серверу"};return nil}
 }
 func clear(){me=nil;rooms=[];users=[];gifts=[];messages=[];active=0}
 func refresh()async{
 let id=active
 guard let s=await call("state",["room":id,"read":id>0]),let u=s.me,id==active else{return}
 me=u;rooms=s.rooms ?? [];messages=s.messages ?? []
 }
 func wallet()async{gifts=await call("wallet")?.items ?? []}
 func admin(_ op:String="",_ id:Int=0,_ amount:Int=0)async{
 if let r=await call("admin",["op":op,"id":id,"amount":amount]) { users=r.users ?? [];closed=r.closed==1 }
 }
}
@main struct VortexApp:App {
 @StateObject var s=Store()
 var body:some Scene { WindowGroup { Root().environmentObject(s).preferredColorScheme(.dark) } }
}
struct Portrait:View{
 let title:String
 var size:CGFloat=54
 var body:some View{
 let colors:[Color]=[.purple,.blue,.pink,.orange,.teal]
 let i=Int(title.unicodeScalars.first?.value ?? 0)%5
 Circle().fill(colors[i].gradient).frame(width:size,height:size).overlay(Text(String(title.prefix(1)).uppercased()).font(.system(size:size*0.42,weight:.semibold)).foregroundStyle(.white))
 }
}
struct Root:View{
 @EnvironmentObject var s:Store
 @Environment(\.scenePhase) var phase
 @State var tab=2
 @State var nick=""
 @State var password=""
 @State var name=""
 @State var register=false
 @State var path=[Int]()
 let labels=["Контакты","Группы","Чаты","Настройки"]
 let icons=["person.crop.circle.fill","person.3.fill","bubble.left.and.bubble.right.fill","gearshape.fill"]
 var body:some View{
 Group{
 if let me=s.me{
 NavigationStack(path:$path){
 Group{
 if tab==3{Profile(user:me)}
 else{Inbox(path:$path,tab:tab)}
 }.safeAreaInset(edge:.bottom){
 HStack(spacing:0){
 ForEach(0..<4,id:\.self){i in
 Button{withAnimation(.spring(duration:0.28)){tab=i}}label:{
 VStack(spacing:3){
 Image(systemName:icons[i]).font(.title3).overlay(alignment:.topTrailing){
 if i==2 && s.rooms.contains(where:{($0.unread ?? 0)>0}) {Circle().fill(.red).frame(width:10,height:10)}
 }
 Text(labels[i]).font(.system(size:10,weight:.medium))
 }.foregroundStyle(i==tab ? Color.blue:Color.secondary).frame(maxWidth:.infinity).padding(.vertical,9).background(i==tab ? Color.white.opacity(0.1):.clear,in:Capsule())
 }
 }
 }.padding(4).background(.ultraThinMaterial,in:Capsule()).overlay(Capsule().stroke(.white.opacity(0.14))).padding(.horizontal,18)
 }.navigationDestination(for:Int.self){id in
 if let r=s.rooms.first(where:{$0.id==id}){Chat(room:r)}
 }
 }
 }else{
 ScrollView{
 VStack(spacing:16){
 Image(systemName:"bubble.left.and.bubble.right.fill").font(.system(size:72)).foregroundStyle(.blue).padding(.top,70)
 Text("VortexChat").font(.largeTitle.bold())
 if register{TextField("Имя",text:$name)}
 TextField("Юзернейм",text:$nick).textInputAutocapitalization(.never).autocorrectionDisabled()
 SecureField("Пароль VortexChat",text:$password)
 Button(register ? "Создать аккаунт":"Войти"){Task{
 if await s.call(register ? "register":"login",["nick":nick,"password":password,"name":name]) != nil {password="";await s.refresh()}
 }}.buttonStyle(.borderedProminent)
 Button(register ? "Уже есть аккаунт":"Регистрация"){register.toggle()}
 }.textFieldStyle(.roundedBorder).padding(30)
 }
 }
 }.task(id:phase){while !Task.isCancelled && phase == .active {await s.refresh();try? await Task.sleep(for:.seconds(3))}}
 .onChange(of:s.me?.id){_,id in if id==nil{path=[];tab=2}}
 .alert("VortexChat",isPresented:Binding(get:{!s.notice.isEmpty},set:{if !$0{s.notice=""}})){Button("OK"){s.notice=""}} message:{Text(s.notice)}
 }
}
struct Inbox:View{
 @EnvironmentObject var s:Store
 @Binding var path:[Int]
 let tab:Int
 @State var q=""
 @State var found=[Person]()
 @State var channels=[Room]()
 @State var newTitle=""
 @State var mode=""
 @State var creating=false
 func open(_ action:String,_ fields:[String:Any]){
 Task{if let id=await s.call(action,fields)?.id{q="";await s.refresh();path.append(id)}}
 }
 var body:some View{
 List{
 if !q.isEmpty{
 ForEach(found){p in Button{open("dm",["id":p.id])}label:{HStack{Portrait(title:p.name);Text(p.title);Text("@"+p.nick).foregroundStyle(.secondary)}}}
 ForEach(channels){r in Button(r.label){open("join",["room":r.id])}}
 }else{
 ForEach(s.rooms.filter{tab==2 || (tab==0 ? $0.kind=="dm":$0.kind != "dm")}){r in
 Button{path.append(r.id)}label:{
 HStack(spacing:12){
 Portrait(title:r.label)
 VStack(alignment:.leading,spacing:5){
 HStack{Text(r.label).font(.headline).lineLimit(1);Spacer();if let t=r.last?.stamp{Text(Date(timeIntervalSince1970:t/1000),style:.time).font(.caption).foregroundStyle(.secondary)}}
 HStack{Text(r.last?.body ?? r.user.map{"@"+$0.nick} ?? "Нет сообщений").lineLimit(2).foregroundStyle(.secondary);Spacer();if let n=r.unread,n>0{Text("\(n)").font(.caption.bold()).padding(5).background(.blue,in:Capsule())}}
 }
 }
 }.buttonStyle(.plain)
 }
 }
 }.listStyle(.plain).navigationTitle(tab==0 ? "Контакты":tab==1 ? "Группы и каналы":"Чаты").navigationBarTitleDisplayMode(.inline)
 .searchable(text:$q,prompt:"Поиск по имени или @нику")
 .task(id:q){let query=q;found=[];channels=[];if query.isEmpty{return};try? await Task.sleep(for:.milliseconds(300));guard !Task.isCancelled,let x=await s.call("find",["q":query]),query==q else{return};found=x.people ?? [];channels=x.rooms ?? []}
 .toolbar{Menu{Button("Создать группу"){mode="group";creating=true};Button("Создать канал"){mode="channel";creating=true}}label:{Image(systemName:"square.and.pencil")}}
 .alert("Публичный чат",isPresented:$creating){TextField("Название",text:$newTitle);Button("Создать"){open("create",["kind":mode,"title":newTitle]);newTitle=""};Button("Отмена",role:.cancel){}}
 }
}
struct Chat:View{
 @EnvironmentObject var s:Store
 let room:Room
 @State var text=""
 @State var profile=false
 var body:some View{
 VStack{
 ScrollViewReader{proxy in
 ScrollView{
 LazyVStack(spacing:5){
 ForEach(s.messages){m in
 let mine=m.uid==s.me?.id
 VStack(alignment:.leading){
 if !mine && room.kind != "dm"{Text(m.name).font(.caption.bold()).foregroundStyle(.cyan)}
 Text(m.body).textSelection(.enabled)
 Text(Date(timeIntervalSince1970:m.stamp/1000),style:.time).font(.caption2).foregroundStyle(.white.opacity(0.7))
 }.padding(10).background(mine ? Color.blue:Color(white:0.16),in:RoundedRectangle(cornerRadius:17)).frame(maxWidth:290,alignment:mine ? .trailing:.leading).frame(maxWidth:.infinity,alignment:mine ? .trailing:.leading).id(m.id)
 }
 }.padding(10)
 }.defaultScrollAnchor(.bottom).onChange(of:s.messages.last?.id){_,id in if let id {proxy.scrollTo(id,anchor:.bottom)}}
 }
 if room.kind != "channel" || room.creator==s.me?.id{
 HStack{TextField("Сообщение",text:$text,axis:.vertical).lineLimit(1...5).padding(11).background(.thinMaterial,in:RoundedRectangle(cornerRadius:22))
 Button{let msg=text;text="";Task{if await s.call("send",["room":room.id,"body":msg])==nil && text.isEmpty{text=msg};await s.refresh()}}label:{Image(systemName:"arrow.up.circle.fill").font(.largeTitle)}.disabled(text.isEmpty)
 }.padding(8)
 }
 }.navigationTitle(room.label).navigationBarTitleDisplayMode(.inline)
 .toolbar{if room.user != nil{Button{profile=true}label:{Portrait(title:room.label,size:34)}}}
 .sheet(isPresented:$profile){if let u=room.user{NavigationStack{Profile(user:u)}}}
 .task{idStart();await s.refresh()}.onDisappear{s.active=0;s.messages=[]}
 }
 func idStart(){s.active=room.id}
}
struct Profile:View{
 @EnvironmentObject var s:Store
 let user:Person
 @State var expanded=false
 @State var selection:Gift?
 @State var store=false
 @State var tab=0
 @State var photos=[PhotosPickerItem]()
 @State var images=[UIImage]()
 var own:Bool{user.id==s.me?.id}
 var body:some View{
 ScrollView{
 VStack(spacing:14){
 ZStack{
 if own && !expanded{
 HStack{ForEach(Array(s.gifts.prefix(4))){g in Text(models[g.model]).font(.title2).frame(width:40,height:40).background(.thinMaterial,in:Circle()).onTapGesture{selection=g};if g.id==s.gifts.first?.id || g.id==s.gifts.dropFirst().first?.id{Spacer()}}}.padding(.horizontal,20)
 }
 if images.isEmpty {Portrait(title:user.name,size:expanded ? 220:108).onTapGesture{withAnimation(.spring()){expanded.toggle()}}}
 else{
 TabView{ForEach(images.indices,id:\.self){i in Image(uiImage:images[i]).resizable().scaledToFill().clipped()}}.tabViewStyle(.page(indexDisplayMode:expanded ? .automatic:.never)).frame(width:expanded ? nil:108,height:expanded ? 360:108).clipShape(RoundedRectangle(cornerRadius:expanded ? 0:54)).onTapGesture{withAnimation(.spring()){expanded.toggle()}}
 }
 }
 Text(user.title).font(.title.bold())
 Text(own ? "Ваш профиль":"@"+user.nick).foregroundStyle(.secondary)
 if own{
 PhotosPicker(selection:$photos,maxSelectionCount:5,matching:.images){Text("Фото на этом iPhone")}
 .onChange(of:photos){_,items in Task{
 var result=[UIImage]()
 for item in items{if let d=try? await item.loadTransferable(type:Data.self),let pic=UIImage(data:d),let small=await pic.byPreparingThumbnail(ofSize:CGSize(width:840,height:840)){result.append(small)}}
 images=result
 if let first=result.first,let d=first.jpegData(compressionQuality:0.8){try? d.write(to:photoURL,options:.atomic)}
 }}
 }
 VStack(alignment:.leading,spacing:9){
 Text("Имя пользователя").font(.caption).foregroundStyle(.secondary)
 Text("@"+user.nick).foregroundStyle(.blue).textSelection(.enabled)
 Divider()
 Text("ID VortexChat").font(.caption).foregroundStyle(.secondary)
 Text(String(user.id))
 if own{Divider();Text("★ \(s.me?.stars ?? 0) звёзд").foregroundStyle(.yellow)}
 }.padding().background(Color(white:0.11),in:RoundedRectangle(cornerRadius:16)).padding(.horizontal)
 if own && user.id==1{NavigationLink("Админ-панель"){Admin()}.buttonStyle(.bordered)}
 Button(own ? "Магазин подарков":"Отправить подарок"){store=true}.buttonStyle(.borderedProminent)
 if own{
 Picker("",selection:$tab){Text("Подарки").tag(0);Text("Группы").tag(1)}.pickerStyle(.segmented).padding(.horizontal,44)
 if tab==0{
 if s.gifts.isEmpty{Text("Пока нет подарков").foregroundStyle(.secondary)}
 LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:5),count:3),spacing:5){
 ForEach(s.gifts){g in Button{selection=g}label:{
 VStack{Text(models[g.model]).font(.system(size:49));Text("№\(g.id)").font(.caption.bold()).foregroundStyle(.white)}.frame(maxWidth:.infinity).aspectRatio(1,contentMode:.fit).background(LinearGradient(colors:[Color.purple.opacity(0.48),Color(white:0.1)],startPoint:.topLeading,endPoint:.bottomTrailing),in:RoundedRectangle(cornerRadius:14))
 }}
 }.padding(.horizontal,8)
 }else{ForEach(s.rooms.filter{$0.kind=="group"}){r in Text(r.label)}}
 Button("Выйти",role:.destructive){Task{if await s.call("logout") != nil{s.clear()}}}.padding()
 }
 }
 }.task{if own{await s.wallet();if let img=UIImage(contentsOfFile:photoURL.path){images=[img]}}}
 .sheet(item:$selection){g in
 VStack(spacing:18){
 Text(models[g.model]).font(.system(size:86))
 Text("\(names[g.model]) №\(g.id)").font(.title2.bold())
 Text("От @"+g.nick)
 Text("Стоимость  \(prices[g.model]) ★").foregroundStyle(.yellow)
 Button("Закрыть"){selection=nil}.buttonStyle(.borderedProminent)
 }.presentationDetents([.medium])
 }
 .sheet(isPresented:$store){Shop(user:user)}
 }
 var photoURL:URL{URL.documentsDirectory.appendingPathComponent("profile-\(user.id).jpg")}
}
struct Shop:View{
 @EnvironmentObject var s:Store
 let user:Person
 @State var choice=0
 @State var confirm=false
 @State var busy=false
 @Environment(\.dismiss) var dismiss
 var body:some View{
 NavigationStack{
 List(0..<6,id:\.self){i in
 Button{choice=i;confirm=true}label:{HStack{Text(models[i]).font(.largeTitle);Text(names[i]);Spacer();Text("\(prices[i]) ★").foregroundStyle(.yellow)}}
 .disabled(busy || (s.me?.stars ?? 0)<prices[i])
 }.navigationTitle("Подарки").alert("Купить для @\(user.nick) за \(prices[choice]) ★?",isPresented:$confirm){
 Button("Купить"){busy=true;Task{let result=await s.call("buy",["id":user.id,"model":choice]);if result != nil{await s.refresh();await s.wallet()};busy=false;dismiss()}}
 Button("Отмена",role:.cancel){}
 }
 }
 }
}
struct Admin:View{
 @EnvironmentObject var s:Store
 @State var q=""
 @State var amount=""
 @State var target=0
 @State var adjust=false
 var body:some View{
 List{
 Button(s.closed ? "Открыть регистрацию":"Закрыть регистрацию"){Task{await s.admin("registration")}}
 ForEach(s.users.filter{q.isEmpty || $0.nick.localizedCaseInsensitiveContains(q)}){u in
 Section("@"+u.nick+" · ID "+String(u.id)){
 Button("★ \(u.stars ?? 0) · Изменить баланс"){target=u.id;amount="";adjust=true}
 if u.id != 1 {
 Button(u.verified==1 ? "Снять галочку":"Выдать галочку"){Task{await s.admin("verified",u.id)}}
 Button(u.premium==1 ? "Снять Premium":"Выдать Premium"){Task{await s.admin("premium",u.id)}}
 Button(u.banned==1 ? "Разблокировать":"Заблокировать",role:.destructive){Task{await s.admin("banned",u.id)}}
 }
 }
 }
 }.navigationTitle("Админка").searchable(text:$q).task{await s.admin()}
 .alert("Изменение баланса",isPresented:$adjust){TextField("Например 100 или -50",text:$amount);Button("Применить"){if let n=Int(amount){Task{await s.admin("stars",target,n)}}};Button("Отмена",role:.cancel){}}
 }
}

