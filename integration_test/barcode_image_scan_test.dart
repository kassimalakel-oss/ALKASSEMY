import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

const l = ['0001101','0011001','0010011','0111101','0100011','0110001','0101111','0111011','0110111','0001011'];
const g = ['0100111','0110011','0011011','0100001','0011101','0111001','0000101','0010001','0001001','0010111'];
const r = ['1110010','1100110','1101100','1000010','1011100','1001110','1010000','1000100','1001000','1110100'];
const parity = ['LLLLLL','LLGLGG','LLGGLG','LLGGGL','LGLLGG','LGGLLG','LGGGLL','LGLGLG','LGLGGL','LGGLGL'];

String ean13(String v) {
  final b = StringBuffer('101');
  final first = int.parse(v[0]);
  for (var i=1;i<=6;i++) { final d=int.parse(v[i]); b.write(parity[first][i-1]=='L'?l[d]:g[d]); }
  b.write('01010');
  for (var i=7;i<13;i++) { b.write(r[int.parse(v[i])]); }
  b.write('101'); return b.toString();
}
String ean8(String v) {
  final b=StringBuffer('101');
  for(var i=0;i<4;i++){b.write(l[int.parse(v[i])]);}
  b.write('01010');
  for(var i=4;i<8;i++){b.write(r[int.parse(v[i])]);}
  b.write('101'); return b.toString();
}
Future<String> fixture(String value, String modules) async {
  const mw=4.0, quiet=12, h=180.0;
  final width=((modules.length+quiet*2)*mw).ceil();
  final rec=ui.PictureRecorder(), canvas=ui.Canvas(rec);
  canvas.drawColor(const ui.Color(0xFFFFFFFF),ui.BlendMode.src);
  final paint=ui.Paint()..color=const ui.Color(0xFF000000);
  for(var i=0;i<modules.length;i++){
    if(modules[i]=='1'){canvas.drawRect(ui.Rect.fromLTWH((i+quiet)*mw,8,mw,h-16),paint);}
  }
  final pic=rec.endRecording(), img=await pic.toImage(width,h.toInt());
  final data=await img.toByteData(format:ui.ImageByteFormat.png);
  img.dispose(); pic.dispose();
  if(data==null) throw StateError('PNG encoding failed');
  final dir=await Directory.systemTemp.createTemp('barcode_mlkit_');
  final file=File('${dir.path}/$value.png');
  await file.writeAsBytes(data.buffer.asUint8List());
  return file.path;
}
void main(){
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  // This integration test invokes the native ML Kit image analyzer on Android.\n  group('Android ML Kit image decoding', () {
    for(final item in [('5901234123457',true),('96385074',false)]){
      testWidgets('decodes ${item.$1} from a generated PNG',(tester) async {
        final value=item.$1, is13=item.$2;
        final path=await fixture(value,is13?ean13(value):ean8(value));
        final controller=MobileScannerController(formats:[is13?BarcodeFormat.ean13:BarcodeFormat.ean8]);
        try {
          final capture=await controller.analyzeImage(path);
          expect(capture?.barcodes.map((b)=>b.rawValue),contains(value));
        } finally {
          await controller.dispose();
          await File(path).parent.delete(recursive:true);
        }
      });
    }
  });
}
