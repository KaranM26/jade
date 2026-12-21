import sys
f,n=sys.argv[1],int(sys.argv[2]); s=open(f).read()
M={1:("&& bounds.contains(iso: $0.date) && own($0.currency) }\n                                    .reduce","&& bounds.contains(iso: $0.date) }\n                                    .reduce"),
2:('"subscriptions", "fitness", "debt_repayments"','"subscriptions", "debt_repayments"'),
3:("public var leftOver: Double { ((moneyIn - bills - everyday) * 100)","public var leftOver: Double { ((moneyIn - bills - everyday - stillToCome.reduce(0) { $0 + $1.amount }) * 100)"),
4:("leftOver < (savingsGoal","leftOver <= (savingsGoal"),
5:("($0.name.lowercased(), $0.name) < ($1.name.lowercased(), $1.name)","$0.name < $1.name"),
6:("let expected = t.income == 0 && profile.income > 0","let expected = t.income == 0")}
a,b=M[n]; assert s.count(a)==1,(n,s.count(a)); open(f,"w").write(s.replace(a,b))
