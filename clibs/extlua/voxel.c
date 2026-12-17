#include <lua.h>
#include <lauxlib.h>
#include <stdint.h>
#include <string.h>

#include "materialapi.h"
#include "voxel.glsl.h"

LUA_API void luaapi_init(lua_State *L);
void materialapi_init(lua_State *L);

#if defined(_WIN32)
#define EXTLUA_EXPORT __declspec(dllexport)
#else
#define EXTLUA_EXPORT __attribute__((visibility("default")))
#endif

#define PARAM 15
#define NPARAM 8
#define TILE 8
#define FLOOR_TILE 512
#define SOIL 1024
#define SIDE 2048

struct data {
	uint16_t mode;
	uint16_t flags;
	float z;
	uint16_t a;
	uint16_t b;
};

struct pdata {
	uint16_t mode;
	uint16_t index;
	float v[2];
};

struct inst {
	float pos[4];
	float src[4];
	float rc[4];
	float prm[NPARAM * 4];
	uint32_t mode;
};

static int ids[6];
static float prm[NPARAM * 4];

static material_error
submit(const struct material_item *item, void *out) {
	struct inst *p = (struct inst *)out;
	const struct data *d = (const struct data *)item->data;
	if (d->mode == PARAM) {
		memset(p, 0, sizeof(*p));
		const struct pdata *q = (const struct pdata *)item->data;
		if (q->index < NPARAM * 2) {
			prm[q->index * 2] = q->v[0];
			prm[q->index * 2 + 1] = q->v[1];
		}
		p->mode = 0;
		return NULL;
	}
	// Full-screen passes carry width and height. The stack and the floor
	// reuse these two fields for layer count or fractional tile anchors.
	p->pos[0] = item->x;
	p->pos[1] = item->y;
	if (d->flags & (FLOOR_TILE | SOIL | SIDE)) {
		p->pos[2] = ((int)d->a - 32768) / 128.0f;
		p->pos[3] = ((int)d->b - 32768) / 128.0f;
	} else if (d->a) {
		p->pos[2] = (float)d->a;
		p->pos[3] = (float)d->b;
	} else {
		float scale = (d->flags & TILE) ? 0.5f : 1.0f;
		p->pos[2] = item->rect.w * scale;
		p->pos[3] = item->rect.h * scale;
	}
	p->src[0] = item->rect.u;
	p->src[1] = item->rect.v;
	p->src[2] = d->z;
	p->src[3] = 0.0f;
	p->rc[0] = item->rect.w;
	p->rc[1] = item->rect.h;
	p->rc[2] = item->rect.ox;
	p->rc[3] = item->rect.oy;
	memcpy(p->prm, prm, sizeof(prm));
	p->mode = (uint32_t)d->mode | ((uint32_t)d->flags << 8);
	return NULL;
}

static void
layout(sg_pipeline_desc *desc) {
	int i;
	desc->layout.attrs[ATTR_voxel_pos].format = SG_VERTEXFORMAT_FLOAT4;
	desc->layout.attrs[ATTR_voxel_src].format = SG_VERTEXFORMAT_FLOAT4;
	desc->layout.attrs[ATTR_voxel_rc].format = SG_VERTEXFORMAT_FLOAT4;
	for (i = 0; i < NPARAM; i++)
		desc->layout.attrs[ATTR_voxel_p0 + i].format = SG_VERTEXFORMAT_FLOAT4;
	desc->layout.attrs[ATTR_voxel_mode].format = SG_VERTEXFORMAT_UINT;
}

static void
pipeline_put(sg_pipeline_desc *desc) {
	layout(desc);
}

static void
pipeline_max(sg_pipeline_desc *desc) {
	layout(desc);
	desc->colors[0].blend = (sg_blend_state) {
		.enabled = true,
		.src_factor_rgb = SG_BLENDFACTOR_ONE,
		.dst_factor_rgb = SG_BLENDFACTOR_ONE,
		.op_rgb = SG_BLENDOP_MAX,
		.src_factor_alpha = SG_BLENDFACTOR_ONE,
		.dst_factor_alpha = SG_BLENDFACTOR_ONE,
		.op_alpha = SG_BLENDOP_MAX,
	};
}

static void
pipeline_add(sg_pipeline_desc *desc) {
	layout(desc);
	desc->colors[0].blend = (sg_blend_state) {
		.enabled = true,
		.src_factor_rgb = SG_BLENDFACTOR_ONE,
		.dst_factor_rgb = SG_BLENDFACTOR_ONE,
		.src_factor_alpha = SG_BLENDFACTOR_ONE,
		.dst_factor_alpha = SG_BLENDFACTOR_ONE,
	};
}

static void
pipeline_stack(sg_pipeline_desc *desc) {
	layout(desc);
	desc->primitive_type = SG_PRIMITIVETYPE_TRIANGLES;
}

static void
pipeline_depth(sg_pipeline_desc *desc) {
	pipeline_max(desc);
	desc->primitive_type = SG_PRIMITIVETYPE_TRIANGLES;
}

static const struct material_hook hooks_put[] = {
	{ "shader", { .shader = voxel_shader_desc } },
	{ "pipeline", { .pipeline = pipeline_put } },
	{ "submit", { .submit = submit } },
	{ NULL, { NULL } },
};

static const struct material_hook hooks_max[] = {
	{ "shader", { .shader = voxel_shader_desc } },
	{ "pipeline", { .pipeline = pipeline_max } },
	{ "submit", { .submit = submit } },
	{ NULL, { NULL } },
};

static const struct material_hook hooks_add[] = {
	{ "shader", { .shader = voxel_shader_desc } },
	{ "pipeline", { .pipeline = pipeline_add } },
	{ "submit", { .submit = submit } },
	{ NULL, { NULL } },
};

static const struct material_hook hooks_stack[] = {
	{ "shader", { .shader = voxel_shader_desc } },
	{ "pipeline", { .pipeline = pipeline_stack } },
	{ "submit", { .submit = submit } },
	{ NULL, { NULL } },
};

static const struct material_hook hooks_depth[] = {
	{ "shader", { .shader = voxel_shader_desc } },
	{ "pipeline", { .pipeline = pipeline_depth } },
	{ "submit", { .submit = submit } },
	{ NULL, { NULL } },
};

static int
lset_id(lua_State *L) {
	int slot = (int)luaL_checkinteger(L, 1);
	if (slot < 0 || slot >= 6)
		return luaL_argerror(L, 1, "slot out of range");
	ids[slot] = (int)luaL_checkinteger(L, 2);
	return 0;
}

static int
lpush(lua_State *L) {
	struct data d;
	int slot = (int)luaL_checkinteger(L, 1);
	if (slot < 0 || slot >= 5)
		return luaL_argerror(L, 1, "slot out of range");
	d.mode = (uint16_t)luaL_checkinteger(L, 2);
	d.flags = (uint16_t)luaL_checkinteger(L, 3);
	d.z = (float)luaL_optnumber(L, 7, 0);
	d.a = (uint16_t)luaL_optinteger(L, 8, 0);
	d.b = (uint16_t)luaL_optinteger(L, 9, 0);
	struct material_push_item item;
	memset(&item, 0, sizeof(item));
	item.x = (float)luaL_checknumber(L, 5);
	item.y = (float)luaL_checknumber(L, 6);
	item.sprite = (int)luaL_checkinteger(L, 4) - 1;
	item.data = &d;
	return material_push(L, ids[slot], &item);
}

static int
lparam(lua_State *L) {
	struct pdata d;
	int slot = (int)luaL_checkinteger(L, 1);
	if (slot < 0 || slot >= 5)
		return luaL_argerror(L, 1, "slot out of range");
	d.mode = PARAM;
	d.index = (uint16_t)luaL_checkinteger(L, 2);
	d.v[0] = (float)luaL_checknumber(L, 3);
	d.v[1] = (float)luaL_checknumber(L, 4);
	struct material_push_item item;
	memset(&item, 0, sizeof(item));
	item.sprite = (int)luaL_checkinteger(L, 5) - 1;
	item.data = &d;
	return material_push(L, ids[slot], &item);
}

static int
ltex(lua_State *L) {
	struct material_push_item item;
	memset(&item, 0, sizeof(item));
	item.sprite = (int)luaL_checkinteger(L, 1) - 1;
	return material_push(L, ids[5], &item);
}

static int
lview(lua_State *L) {
	luaL_checktype(L, 1, LUA_TUSERDATA);
	lua_getiuservalue(L, 1, 1);
	return 1;
}

int
luaopen_ext_material_voxel(lua_State *L) {
	luaL_checkversion(L);
	luaL_Reg l[] = {
		{ "set_id", lset_id },
		{ "push", lpush },
		{ "param", lparam },
		{ "tex", ltex },
		{ "view", lview },
		{ NULL, NULL },
	};
	luaL_newlib(L, l);
	lua_pushinteger(L, sizeof(struct inst));
	lua_setfield(L, -2, "instance_size");
	material_push_hooks(L, hooks_stack);
	lua_setfield(L, -2, "hooks_stack");
	material_push_hooks(L, hooks_depth);
	lua_setfield(L, -2, "hooks_depth");
	material_push_hooks(L, hooks_put);
	lua_setfield(L, -2, "hooks_put");
	material_push_hooks(L, hooks_max);
	lua_setfield(L, -2, "hooks_max");
	material_push_hooks(L, hooks_add);
	lua_setfield(L, -2, "hooks_add");
	return 1;
}

EXTLUA_EXPORT int
extlua_init(lua_State *L) {
	luaapi_init(L);
	materialapi_init(L);
	luaL_Reg l[] = {
		{ "ext.material.voxel", luaopen_ext_material_voxel },
		{ NULL, NULL },
	};
	luaL_newlib(L, l);
	return 1;
}
