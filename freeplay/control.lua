local Event = require 'lib.event'  
require 'lib.token'                
require 'lib.fancy_time'           
require 'lib.task'                 
require 'lib.chunk_jobs'           
require 'lib.config'               
require 'lib.debug_log'            
require 'lib.compat'               
require 'lib.server'               
require 'lib.freeplay'             
require 'lib.sessions'             
require 'lib.manager'              
require 'lib.jail'                 
require 'lib.untrusted'            
require 'lib.player_status'        
require 'lib.antigrief'            
require 'lib.leave_report'         
require 'lib.player_presence'      
require 'lib.commands'             
require 'commands.trust'           
require 'commands.fp'              
require 'commands.fpo'             
require 'lib.translate_chat_emit'  
require 'commands.sessions'        
require 'commands.news'            
require 'commands.jail'            
require 'gui.init'                 
require 'gui.top_buttons'          
require 'gui.antigrief_panel'      
require 'gui.admin_panel'          
require 'gui.welcome_screen'       
require 'lib.rate_calc'            
require 'gui.rate_calc_button'     
require 'gui.rate_calc_window'     
require 'lib.car_finder'           
require 'gui.car_finder_button'    
require 'lib.feedback'             
require 'gui.feedback_window'      
require 'gui.feedback_button'      
require 'lib.todo_list'            
require 'gui.todo_list_window'     
require 'gui.todo_list_dialog'     
require 'gui.todo_list_button'     
require 'gui.tools_panel'          
require 'lib.even_distribution'      
require 'gui.even_distribution_button' 
require 'lib.circuit_highlight'        
require 'gui.circuit_highlight_button' 
require 'lib.inserter_throughput'        
require 'gui.inserter_throughput_button' 
require 'lib.belt_visualizer'        
require 'gui.belt_visualizer_button' 
require 'lib.auto_pipe_connectors'        
require 'gui.auto_pipe_connectors_button' 
require 'lib.show_signals'        
require 'gui.show_signals_button' 
require 'lib.show_entity_info'    
require 'lib.bp_params'            
require 'gui.bp_params_window'     
require 'gui.bp_params_button'     
require 'lib.spawn_logo'           
require 'lib.server_select'        
require 'gui.server_select_window' 
require 'gui.locales_menu'         
require 'lib.mandatory_spaghetti'  
require 'lib.turret_filler'        
require 'gui.turret_filler_menu'   
require 'gui.status_button'        
require 'gui.admin_panel.modules'  
_G.Server = require 'lib.server'   
_G.Token = require 'lib.token'     
_G.Sessions = require 'lib.sessions' 
_G.ServerSelect = require 'lib.server_select' 
_G.RconToggles = require 'gui.admin_panel.rcon_toggles' 
_G.PlayerStatus = require 'lib.player_status' 
_G.FpModules = {
    constants = require 'constants',
    config = require 'lib.config',
    spawn_logo = require 'lib.spawn_logo',
    circuit_highlight = require 'lib.circuit_highlight',
    crash_site = require 'crash-site',
    jail = require 'lib.jail',
    show_entity_info = require 'lib.show_entity_info',
    antigrief_core = require 'lib.antigrief.core',
    antigrief_entity_protection = require 'lib.antigrief.entity_protection',
    antigrief_weapons = require 'lib.antigrief.weapons',
    admin_panel = require 'gui.admin_panel',
    fast_start = require 'gui.admin_panel.toggles.fast_start',
    fast_start_mech = require 'gui.admin_panel.toggles.fast_start_mech',
    antigrief_logging = require 'lib.antigrief.logging',
    todo_list = require 'lib.todo_list',
    task = require 'lib.task',
    admin_presence = require 'lib.antigrief.admin_presence',
    manager = require 'lib.manager',
    compat = require 'lib.compat',
    rate_calc_calc = require 'lib.rate_calc.calc',
    mapshot = require 'lib.mapshot',
    mapshot_page = require 'lib.mapshot.page',
    chunk_jobs = require 'lib.chunk_jobs',
}
Event.on_init(
    function()
        log('[factorio-polska] scenario loaded — all modules initialized')
        game.print({ 'fp-general.scenario-loaded' })
    end
)
