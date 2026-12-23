// The two natives this plugin uses from the TF2Attributes plugin, which must run on the
// server: https://github.com/FlaminSarge/tf2attributes

native bool TF2Attrib_SetByName(int entity, const char[] attribute, float value);
native bool TF2Attrib_RemoveByName(int entity, const char[] attribute);

public SharedPlugin __pl_tf2attributes =
{
	name = "tf2attributes",
	file = "tf2attributes.smx",
	required = 1
};
