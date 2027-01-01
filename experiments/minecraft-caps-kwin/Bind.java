class Bind {
 static int presses, releases, view;
 static void change(boolean down){
  if(down && "1".equals(System.getenv("CAPS_FIXTURE_EXIT")))Runtime.getRuntime().halt(42);
  if(down){presses++;view=(view+1)%3;}else releases++;
 }
 static void guard(){
  if(!"caps-private".equals(System.getenv("WAYLAND_DISPLAY")) || !System.getenv("XDG_RUNTIME_DIR").startsWith("/tmp/caps-private-")||System.getenv("DISPLAY")==null)throw new IllegalStateException();
 }
 static void end(String label){
  System.out.printf("WITNESS %s pressed=%d released=%d view=%d%n",label,presses,releases,view);
  if(presses!=1||releases!=1||view!=1)System.exit(5);
 }
}
