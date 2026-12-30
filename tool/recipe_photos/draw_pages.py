import json,os
from PIL import Image,ImageDraw,ImageFont,ImageFilter
F='C:/Windows/Fonts/'
def font(n,s): return ImageFont.truetype(F+n,s)
class Page:
    def __init__(s,w,h,bg='white',fg='#222'):
        s.im=Image.new('RGB',(w,h),bg); s.d=ImageDraw.Draw(s.im); s.fg=fg; s.lines=[]
    def line(s,x,y,t,f,fill=None):
        s.d.text((x,y),t,font=f,fill=fill or s.fg)
        a=s.d.textbbox((x,y),t,font=f)
        s.lines.append({'t':t,'b':list(map(round,a))}); return a
    def para(s,x,y,w,t,f,lead=1.35,first=0,hang=0,after=0):
        cur='';out=[];ind=first
        for word in t.split(' '):
            n=(cur+' '+word).strip()
            if s.d.textlength(n,font=f)>w-ind and cur: out.append((ind,cur)); cur=word; ind=hang
            else: cur=n
        out.append((ind,cur))
        for i,t in out: s.line(x+i,y,t,f); y+=int(f.size*lead)
        return y+after
    def save(s,name,rot=0):
        json.dump([{'lines':s.lines}],open(f'scratch/pages/{name}.json','w',encoding='utf-8'))
        im=s.im.rotate(rot,expand=True,fillcolor=s.im.getpixel((2,2)),resample=Image.BICUBIC) if rot else s.im
        im.filter(ImageFilter.GaussianBlur(0.8)).save(f'scratch/pages/{name}.jpg',quality=85)

# 1 cookbook: ingredients beside numbered steps
p=Page(1500,2000,'#f7f3ea'); b=font('georgia.ttf',30); h=font('georgiab.ttf',30)
p.line(120,110,'Smoky Chickpea Stew',font('georgiab.ttf',74))
p.line(120,215,'Serves 4',b); p.line(420,215,'Prep time: 15 minutes',b); p.line(900,215,'Cook time: 40 minutes',b)
p.para(120,285,1250,'This is the stew I make when the fridge is empty. It keeps for days and tastes better on the second one, so make the whole pot.',b)
y=430; p.line(120,y,'INGREDIENTS',h); y+=55
for t in ['2 tablespoons olive oil','1 large yellow onion, finely chopped','4 garlic cloves, minced','1½ teaspoons smoked paprika','½ teaspoon ground cumin','2 (15-ounce) cans chickpeas, drained and rinsed','1 (14-ounce) can crushed tomatoes','3 cups vegetable broth','Kosher salt and freshly ground black pepper','5 ounces baby spinach','Crusty bread, for serving']:
    y=p.para(120,y,390,t,b,hang=25,after=10)
y=430; p.line(600,y,'METHOD',h); y+=55
for i,t in enumerate(['Heat the oil in a large pot over medium heat. Add the onion and cook, stirring now and then, until soft and golden, 8 to 10 minutes.','Stir in the garlic, paprika and cumin and cook until fragrant, about 1 minute.','Add the chickpeas, tomatoes and broth. Season with salt and pepper. Bring to a boil, then lower the heat and simmer, uncovered, until slightly thickened, about 25 minutes.','Mash a few of the chickpeas against the side of the pot. Stir in the spinach and cook until wilted, 2 minutes. Taste and add more salt if needed. Serve with the bread.']):
    y=p.para(600,y,770,f'{i+1}. {t}',b,hang=35,after=18)
p.line(700,1900,'142',b); p.save('cookbook',1.2)

# 2 magazine: ingredients in two columns under a heading, unnumbered method across
p=Page(1400,1900); b=font('times.ttf',32); h=font('arialbd.ttf',32)
p.line(100,90,'LEMON RICOTTA PANCAKES',font('arialbd.ttf',62))
p.line(100,185,'Makes 12 pancakes  •  Total time 25 min',font('arial.ttf',28))
y=270; p.line(100,y,'You will need',h)
y=325
for t in ['1½ cups all-purpose flour','2 tsp baking powder','¼ tsp salt','2 tbsp sugar','1 cup ricotta']: y=p.para(100,y,560,t,b)
y2=325
for t in ['¾ cup milk','3 eggs, separated','1 lemon, zested and juiced','Butter, for frying','Maple syrup, to serve']: y2=p.para(750,y2,560,t,b)
y=580; p.line(100,y,'How to make it',h); y+=55
for t in ['Whisk the flour, baking powder, salt and sugar in a big bowl. In another bowl, mix the ricotta, milk, egg yolks, lemon zest and juice until smooth.','Beat the egg whites to soft peaks. Stir the ricotta mixture into the dry ingredients until just combined, then fold in the whites.','Melt a little butter in a non-stick frying pan over a medium heat. Drop in 3 tablespoons of batter for each pancake and cook for 2 minutes until bubbles appear. Flip and cook for 1 minute more.','Keep warm in a low oven while you cook the rest. Serve with maple syrup.']:
    y=p.para(100,y,1200,t,b,after=16)
y+=20; p.line(100,y,'Tips',h); y+=50
p.para(100,y,1200,'Leftover pancakes freeze well. Reheat them in the toaster straight from the freezer.',b)
p.save('magazine')

# 3 recipe card, no headings, casual font
p=Page(1300,850,'#fffdf5','#1a2a5a'); b=font('comic.ttf',34)
p.line(420,40,"Grandma's Banana Bread",font('comicbd.ttf',48))
y=130
for a,c in zip(['3 ripe bananas','1/3 C melted butter','3/4 C sugar','1 egg, beaten'],['1 tsp vanilla','1 tsp baking soda','pinch of salt','1 1/2 C flour']):
    p.line(80,y,a,b); p.line(700,y,c,b); y+=52
y+=20
y=p.para(80,y,1130,'Mash bananas and stir in the melted butter. Mix in sugar, egg and vanilla. Sprinkle the baking soda and salt over and mix in. Add the flour last.',b)
p.para(80,y+10,1130,'Pour into a buttered loaf pan. Bake at 350°F for 1 hour. Cool before slicing.',b)
p.save('card',-0.8)

# 4 phone screenshot of a recipe site
p=Page(1080,2340); b=font('segoeui.ttf',40); h=font('segoeuib.ttf',52)
p.line(50,25,'9:41',font('segoeui.ttf',34)); p.line(960,25,'83%',font('segoeui.ttf',34))
p.line(50,130,'One-Pan Garlic Butter',font('segoeuib.ttf',76)); p.line(50,225,'Chicken Thighs',font('segoeuib.ttf',76))
s=font('segoeuib.ttf',30)
for x,l,v in [(50,'PREP TIME','10 mins'),(400,'COOK TIME','30 mins'),(750,'SERVINGS','4')]:
    p.line(x,360,l,s,'#777'); p.line(x,405,v,b)
p.line(50,510,'Ingredients',h); p.line(700,518,'1x   2x   3x',b); y=600
for t in ['8 bone-in, skin-on chicken thighs (about 3 pounds)','2 tablespoons unsalted butter, softened','6 cloves garlic, minced','1 teaspoon Italian seasoning','1/2 cup low-sodium chicken broth','Juice of 1 lemon','fresh parsley, chopped, for garnish']:
    p.line(55,y,'•',b); y=p.para(105,y,900,t,b,after=16)
p.line(50,y+25,'Instructions',h); y+=115
for i,t in enumerate(['Preheat the oven to 425°F. Pat the chicken dry and season on both sides.','Mix the butter, garlic and Italian seasoning. Rub it under and over the skin.','Pour the broth and lemon juice into the pan. Roast 30 to 35 minutes, until the thickest part reads 165°F.','Rest 5 minutes, then spoon the pan juices over and top with parsley.']):
    p.line(50,y,f'{i+1}.',b); y=p.para(105,y,920,t,b,after=20)
p.save('screenshot')

# 5 cookbook without headings: amounts in a column of their own, big step numbers, name over the steps, two photos
p=Page(1500,2000,'#fbfaf7'); b=font('GARA.TTF',36); q=font('GARABD.TTF',36)
p.line(620,120,'Weeknight Beef Ragù',font('GARABD.TTF',80)); p.line(620,225,'SERVES 6',font('GARA.TTF',30))
p.para(620,290,760,'My mother simmers hers for three hours. This one takes less than one and nobody has complained yet.',font('GARAIT.TTF',36))
y=300
for a,t in [('2 tbsp','olive oil'),('1','onion, diced'),('2','carrots, finely diced'),('1 lb','ground beef'),('¼ cup','tomato paste'),('1 cup','dry red wine'),('1 can','whole peeled tomatoes, crushed by hand'),('2 sprigs','thyme'),('1 lb','rigatoni')]:
    p.line(110,y,a,q); y=p.para(260,y,270,t,b,after=8)
y+=15;p.line(110,y,'FOR THE TOPPING',font('GARABD.TTF',30)); y+=50
for a,t in [('½ cup','grated Parmesan'),('¼ cup','breadcrumbs, toasted')]:
    p.line(110,y,a,q); y=p.para(260,y,270,t,b,after=8)
y=480; big=font('GARABD.TTF',70)
for i,t in enumerate(['Warm the oil in a heavy pot over medium-high heat. Add the onion and carrots with a big pinch of salt and cook until they start to brown, about 10 minutes.','Add the beef and break it up with a spoon. Cook until no pink is left and the bottom of the pot is well browned, 8 minutes. Stir in the tomato paste.','Pour in the wine and let it bubble until almost gone. Add the tomatoes, thyme and 1 cup of water. Simmer for 30 minutes, stirring from time to time, un-']):
    p.line(620,y,str(i+1),big); y=p.para(690,y+8,690,t,b,after=30)
p.line(110,1920,'86 | Pasta and grains',font('GARA.TTF',28)); p.save('ragu1',-1.5)
p=Page(1500,900,'#fbfaf7')
y=p.para(690,120,690,'til the sauce is thick and glossy. Fish out the thyme.',b,after=30)
for i,t in enumerate(['Meanwhile, cook the rigatoni in plenty of salted water until 1 minute short of the time on the package. Drain, keeping back a mug of the water.','Toss the pasta with the sauce and a splash of the water. Top with the Parmesan and breadcrumbs.']):
    p.line(620,y,str(i+4),big); y=p.para(690,y+8,690,t,b,after=30)
p.line(1340,830,'87',font('GARA.TTF',28)); p.save('ragu2',0.6)
