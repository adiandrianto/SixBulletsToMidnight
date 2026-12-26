using System;
using System.Drawing;
using System.Drawing.Imaging;
using System.IO;
public class Noir {
 const int W=484,H=274;
 static Color[] p=Array.ConvertAll("101010 252422 46433f 77716a b1a79a efe1c7".Split(' '),s=>ColorTranslator.FromHtml("#"+s));
 static string[] names={"01_dustwater","02_mercy_springs","03_coyote_crossing","04_cinder_gulch","05_hollow_creek","06_dustwater_chapel","midnight"};
 static string[] title={"6 PM    Dustwater","7 PM    Mercy Springs","8 PM    Coyote Crossing","9 PM    Cinder Gulch","10 PM   Hollow Creek","11 PM   Dustwater Chapel","12 AM   Midnight"};
 static string[] style={"a_drifters","b_squall","c_wisps"};
 static int Wrap(int x){return (x%W+W)%W;}
 static void Line(Bitmap b,int x,int y,int n,int c){
 if(y<0||y>=H)return;
 for(int j=0;j<n;j++)b.SetPixel(Wrap(x+j),y,p[c]);}
 // Hand-plotted windward profiles. Each cloud is drawn on a cylinder.
 static int[][] ridges={
 new[]{0,0,14,2,23,2,33,7,38,7,42,6,53,14,59,15,65,13,68,10,75,12,81,12,87,8,96,7,102,4,113,4,128,1,145,0},
 new[]{0,0,23,3,29,6,36,6,41,5,52,16,59,19,65,18,70,14,76,15,83,13,88,9,93,10,101,6,120,5,131,2,147,2,163,0},
 new[]{0,0,22,2,35,7,43,7,49,5,55,6,64,4,78,4,90,1,112,0},
 new[]{0,0,18,3,27,3,36,10,41,11,45,9,53,16,61,17,69,14,72,10,78,10,86,5,95,4,102,1,117,0}};
 static void Bank(Bitmap b,int x,int y,int id,double s,double h,int seed,int color){
 var rr=new Random(seed);
 int[] a=ridges[id]; int w=(int)(a[a.Length-2]*s);
 int k=0;
 for(int j=0;j<w;j++){
 double t=j/s;
 while(t>a[k+2])k+=2;
 double height=h*(a[k+1]+(a[k+3]-a[k+1])*(t-a[k])/(a[k+2]-a[k]));
 int top=(int)Math.Round(height+rr.NextDouble()*1.3-.65);
 int floor=(int)Math.Round(Math.Sin(j*.12+seed)*.67+Math.Sin(j*.042)*.8);
 for(int z=-top;z<=floor;z++)Line(b,x+j,y+z,1,color);
 }
 for(int j=0;j<8;j++){
 int len=rr.Next(4,Math.Max(6,w/4)),xx=x+rr.Next(-9,w-len+5);
 Line(b,xx,y+rr.Next(1,5),len,color);}
 for(int j=0;j<4;j++)Line(b,x+rr.Next(-22,8),y+rr.Next(-2,4),rr.Next(2,13),color);
 }
 static Bitmap Cloud(int v,int layer){
 Bitmap b=new Bitmap(W,H);
 int c=layer==0&&v!=2?1:0;
 Action<int,int,int,double,double> bank=(x,y,id,s,h)=>Bank(b,x,y,id,s,h,x+v+layer,c);
 switch(v*2+layer){
 case 0:bank(-46,65,0,.83,.6);bank(119,88,2,.72,.62);bank(316,43,3,.91,.9);bank(270,99,2,.7,.5);break;
 case 1:bank(-92,24,1,1.08,1.1);bank(83,46,0,.92,1);bank(293,19,3,.8,.8);break;
 case 2:bank(-67,77,1,1.25,1.1);bank(53,73,3,.94,.88);bank(209,97,0,1,.72);bank(320,48,1,1.19,1.4);break;
 case 3:bank(-87,29,0,1.55,1.7);bank(73,22,3,1.12,1.45);bank(257,56,1,1.27,1.32);bank(374,43,3,.87,1.05);break;
 case 4:bank(-61,53,2,1.14,.48);bank(155,73,2,.82,.44);bank(310,24,0,.62,.49);bank(362,93,2,.69,.42);break;
 case 5:bank(-64,20,2,1.35,.72);bank(100,39,2,.72,.73);bank(246,59,0,.79,.57);break;
 }
 return b;}
 static Bitmap Sky(int i,int v){
 Bitmap b=new Bitmap(W,H);
 Random rr=new Random(62);
 int baseColor=i==0?4:i==1?3:2;
 if(v==2&&i>=5)baseColor=1;
 using(var g=Graphics.FromImage(b))g.Clear(p[baseColor]);
 // Torn horizontal strokes of light, confined to the horizon.
 int start=new[]{80,87,97,106,116,124,128}[i]+new[]{6,-11,1}[v];
 for(int x=0;x<W;x++){
 int y0=start+(int)(2*Math.Sin(x*.046)+1.5*Math.Cos(x*.013)+rr.NextDouble()*2);
 for(int y=y0;y<H;y++)b.SetPixel(x,y,p[Math.Min(4,baseColor+1)]);
 }
 for(int j=0;j<100;j++){
 int yy=rr.Next(-15,14);
 Line(b,rr.Next(W),start+yy,rr.Next(2,yy>-6&&yy<6?46:16),yy<0?Math.Min(4,baseColor+1):baseColor);
 }
 if(i==0||v==1){
 int top=i==0?3:baseColor-1;
 for(int j=0;j<250;j++){
 int x=rr.Next(W),y=rr.Next(0,28);
 Line(b,x,y,rr.Next(2,Math.Max(4,65-y*3)),top);}
 }
 int cx=new[]{202,0,280,265,249,233,220}[i],cy=new[]{103,0,118,94,70,51,38}[i];
 int r=(i==0?29:27)+new[]{2,4,-4}[v];
 rr=new Random(104);
 int count=new[]{0,1,10,19,26,33,38}[i]*new[]{1,1,3}[v];
 for(int j=0;j<count;j++){
 int x=rr.Next(2,W-2),y=rr.Next(2,106);
 int col=rr.Next(3,6);
 if(y>=start-7||Math.Pow(x-cx,2)+Math.Pow(y-cy,2)<(r+4)*(r+4))continue;
 b.SetPixel(x,y,p[col]);
 if(v==2&&j%23==2){Line(b,x-1,y,3,3);Line(b,x,y-1,1,3);Line(b,x,y+1,1,3);Line(b,x,y,1,5);}
 }
 if(i!=1)for(int y=0;y<H;y++)for(int x=cx-r;x<=cx+r;x++)
 if((x-cx)*(x-cx)+(y-cy)*(y-cy)<=r*r)b.SetPixel(x,y,p[5]);
 return b;}
 static void Tile(Graphics g,Bitmap b,int x){
 x=Wrap(x);g.DrawImageUnscaled(b,x,0);g.DrawImageUnscaled(b,x-W,0);}
 public static void Run(string root){
 Directory.SetCurrentDirectory(root);
 string dst="assets/BG/skies/",review="tools/sky_review/";
 using(var sheet=new Bitmap(1500,1196))
 using(var g=Graphics.FromImage(sheet))
 using(var font=new Font("Consolas",13,FontStyle.Bold)){
 g.Clear(p[0]);
 for(int v=0;v<3;v++){
 int x=12+v*496;
 g.DrawString(new[]{"A    DRIFTERS","B    SQUALL","C    WISPS"}[v],font,Brushes.Wheat,x,10);
 using(var far=Cloud(v,0))using(var near=Cloud(v,1)){
 far.Save(dst+"clouds/"+style[v]+"_far.png",ImageFormat.Png);
 near.Save(dst+"clouds/"+style[v]+"_near.png",ImageFormat.Png);
 for(int i=0;i<7;i++){
 string name=names[i]+"_"+style[v]+".png";
 using(var b=Sky(i,v)){
 b.Save(dst+names[i]+"/"+name,ImageFormat.Png);
 using(var gg=Graphics.FromImage(b)){ Tile(gg,far,-i*13);Tile(gg,near,-i*31);}
 b.Save(review+"mockups/"+name,ImageFormat.Png);
 int y=39+i*165;
 if(v==0)g.DrawString(title[i],font,Brushes.AntiqueWhite,x,y);
 g.DrawImageUnscaledAndClipped(b,new Rectangle(x,y+24,W,126));
 }
 }
 }
 }
 sheet.Save(review+"noir.png",ImageFormat.Png);
 }
 }
}

