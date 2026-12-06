package backend;

#if BROWSER_BUILD
import crowplexus.hscript.Expr;
import crowplexus.hscript.Interp;
import crowplexus.hscript.Parser;
import states.PlayState;

@:access(states.PlayState)
class BrowserHaxe
{
	static final scriptKeys:Map<String, Map<String, Array<String>>> = [];

	public static function clear():Void
	{
		scriptKeys.clear();
	}

	public static function run(game:PlayState, path:String, code:String):Dynamic
	{
		if (game == null || game.keysArray == null || code == null || code.length > 4096) return null;
		try
		{
			var expr = new Parser().parseString(code);
			validate(expr);
			var saved = scriptKeys.get(path);
			if (saved == null)
			{
				saved = [];
				scriptKeys.set(path, saved);
			}
			var keys = game.keysArray.copy();
			var view = {
				keysArray: keys.copy(),
				variables: {
					get: (name:String) -> saved.get(name)?.copy(),
					set: (name:String, value:Dynamic) -> {
						if (validKeys(value, keys))
						{
							var bindings:Array<String> = cast value;
							saved.set(name, bindings.copy());
						}
					},
					remove: (name:String) -> saved.remove(name)
				},
				unspawnNotes: {
					sort: (compare:Dynamic) -> {
						var sorted = game.unspawnNotes.copy();
						sorted.sort((a, b) -> {
							var order:Dynamic = compare({strumTime: a.strumTime}, {strumTime: b.strumTime});
							return (order is Int) ? order : 0;
						});
						game.unspawnNotes = sorted;
					}
				}
			};
			var interp = new BrowserHaxeInterp();
			interp.variables.remove('trace');
			interp.variables.set('game', view);
			var result = interp.execute(expr);
			if (validKeys(view.keysArray, keys)) game.keysArray = view.keysArray.copy();
			return result is String || result is Bool || result is Float ? result : null;
		}
		catch (error:Dynamic)
		{
			js.Browser.console.warn('Browser runHaxeCode failed', path, error);
			return null;
		}
	}

	static function validKeys(value:Dynamic, keys:Array<String>):Bool
	{
		if (!(value is Array)) return false;
		var array:Array<Dynamic> = cast value;
		if (array.length != keys.length) return false;
		for (key in keys) if (!array.contains(key)) return false;
		return true;
	}

	static function validate(expr:Expr, inComparator:Bool = false):Void
	{
		if (expr == null) return;
		// Limit scripts to the syntax needed by the exposed game operations.
		switch (expr)
		{
			case EConst(_) | EIdent(_) | EIgnore(_):
			case EBlock(items) | EArrayDecl(items):
				for (item in items) validate(item, inComparator);
			case EParent(value) | EReturn(value) | EVar(_, null, value, _):
				validate(value, inComparator);
			case EUnop('-', true, value):
				validate(value, inComparator);
			case EField(owner, 'keysArray' | 'variables' | 'unspawnNotes' | 'strumTime', _):
				validate(owner, inComparator);
			case EBinop('=', EField(EIdent('game'), 'keysArray', _), right) if (!inComparator):
				validate(right);
			case EBinop('==' | '!=' | '<' | '>', left, right):
				validate(left, inComparator);
				validate(right, inComparator);
			case EArray(owner, EConst(CInt(index))) if (index >= 0):
				validate(owner, inComparator);
			case EIf(condition, yes, no):
				validate(condition, inComparator);
				validate(yes, inComparator);
				validate(no, inComparator);
			case ECall(EField(owner, 'copy', _), []) if (!inComparator):
				validate(owner);
			case ECall(EField(EField(EIdent('game'), 'variables', _), 'get' | 'set' | 'remove', _), args) if (!inComparator):
				for (arg in args) validate(arg);
			case ECall(EField(EField(EIdent('game'), 'unspawnNotes', _), 'sort', _),
				[EFunction(args, body, null, null)]) if (!inComparator && args.length == 2):
				for (arg in args) if (arg.t != null || arg.value != null) throw 'Unsupported sort argument';
				validate(body, true);
			default:
				throw 'Unsupported browser HScript expression';
		}
	}
}

private class BrowserHaxeInterp extends Interp
{
	override function fcall(owner:Dynamic, field:String, args:Array<Dynamic>):Dynamic
	{
		if (field == 'copy' && owner is Array)
		{
			var array:Array<Dynamic> = cast owner;
			return array.copy();
		}
		return super.fcall(owner, field, args);
	}
}
#end
