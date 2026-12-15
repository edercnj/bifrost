import com.bifrost.b8583.dialect.*;
import com.bifrost.b8583.pack.IsoPacker;
import com.bifrost.b8583.unpack.IsoUnpacker;
import java.util.Map;
import java.nio.charset.StandardCharsets;

public class Verifica {
    static int failures;
    static void check(IsoDialect profile, String id) {
        var fields = Map.of(3, "003000", 4, "000000010000");
        String prefix = profile.dialectName()+" "+id+" ";
        try {
            byte[] raw = new IsoPacker(profile).pack(id, fields);
            String wire = new String(raw, StandardCharsets.US_ASCII);
            var msg = new IsoUnpacker(profile).unpack(raw);
            String result = msg.mti().toMtiString();
            boolean ok = id.equals(result) && msg.fields().size() == 2 && "3000".equals(msg.fields().get(3)) && "10000".equals(msg.fields().get(4)) && java.util.Arrays.equals(raw, new IsoPacker(profile).pack(result, msg.fields()));
            if (!ok) failures++;
            System.out.println(prefix+wire+" -> "+result+" "+msg.fields().get(3)+" "+msg.fields().get(4)+" "+(ok?"OK":"FALHOU"));
        } catch (RuntimeException e) {
            failures++;
            System.out.println(prefix+"FALHOU "+e);
        }
    }
    public static void main(String[] args) {
        check(IsoDialects.BASE_1987, "0200");
        check(IsoDialects.BASE_1993, "1200");
        check(IsoDialects.BASE_2021, "200");
        check(IsoDialects.BASE_2021, "2200");
        if (failures>0) System.exit(1);
    }
}
