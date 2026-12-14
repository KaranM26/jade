// Android probes: calls the compiled Kotlin core directly. Prints "R|<case>|<text>" like the iOS harness.
public class A {
  static void out(String c, String s) { System.out.println("R|" + c + "|" + s); }
  public static void main(String[] x) {
    jade.core.StatementImport si = jade.core.StatementImport.INSTANCE;
    String[] vs = {"2600","2.600","2,600","1.200,50","1,200.50","-240","−240","12,50","12.50","2 600","€2.600","1'200","0,5",".5","(240)","","abc","1.125","0.125","7.125","7,5","1.500","2.500"};
    for (String s : vs) out("D1.android", "\"" + s + "\" -> StatementImport.amount = " + si.amount(s));
    // D2: Android projection rate parsed by StatementImport.amount (ModulesScreens.kt:301)
    for (String r : new String[]{"5","7.5","7,5","7.125","0.125","-5"}) {
      Double v = si.amount(r); double rate = v == null ? 0.0 : v;
      jade.core.Savings.Projection p = jade.core.Savings.INSTANCE.project(10000.0, 100.0, rate, 10);
      out("D2", "rate field \"" + r + "\" -> " + v + " -> clamped " + p.getRate() + " ; 10y end " + p.getGrow().get(p.getGrow().size()-1));
    }
    jade.core.Money m = jade.core.Money.INSTANCE;
    out("F12", "Money.num(250.5, 0) = \"" + m.num(250.5, 0) + "\" (Android Savings default monthly field, ModulesScreens.kt:266)");
    out("A13", "Android Money.text(-24, \"€\", 0) = \"" + m.text(-24.0, "€", 0) + "\"; Money.num(-24,0) = \"" + m.num(-24.0, 0) + "\"");
  }
}
